# B05 — SwiGLU, GeGLU and the precision of gated MLP products

**Sága | RuneForgeAI Research Skald · 2026-12-28 · Clean-room mathematical study**

## Why gated products deserve their own proof

Modern decoder models often use a product of two projected activation branches. The operation is simple algebraically and exceptionally revealing numerically: rare spikes in either branch can create an extreme product distribution, while quantization noise from both branches propagates multiplicatively. The [external compiler status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) records the author's NanoLM-25M-Instruct findings of a SwiGLU-product range reaching roughly 760 with median near 0.1, despite the model's modest size. This was among the operations most harmed by eight-bit quantization. Their later mixed 16/4/16 mode attempt failed on an early down projection while producing hardware parameters, and a 16/16 mode passed that specific compilation step. Neither observation proves a universally correct precision policy, nor a general restriction on Hailo-10H execution.

The question for Æsir is not merely which graph syntax lowers to a multiplication. It is how to ensure that its import, precision planning and verified execution preserve the semantic role of each branch across ordinary unmodified model checkpoints.

## Function-level contract

For hidden state x, define gate input a=W_gx+b_g, up branch u=W_ux+b_u, transformed gate v=f(a), gated product p=v⊙u, and output d=W_dp+b_d. The common SwiGLU gate is f(a)=a σ(a) with σ(a)=1/(1+exp(-a)). For GeGLU one possible gate uses GELU f(a)=a Φ(a), with Φ the standard normal cumulative distribution; implementations may instead use a tanh approximation that must match model metadata. Some architectures arrange the projections jointly or store transposed matrices. Native import must identify the semantic gate and up role rather than assuming alphabetical tensor ordering. The product shape is the expanded intermediate width; the down projection reduces back to the residual width.

SiLU differs from a ReLU: negative a yields negative values of modest magnitude, not exact zero. Thus an unsigned encoding that assumes nonnegative gate output can destroy a meaningful portion of the distribution. For large positive a, SiLU approaches a; for large negative a, it approaches zero from below. A numerically stable sigmoid should avoid overflow from indiscriminately evaluating exp(-a) at extreme negative values. The scalar reference may branch on sign: use 1/(1+exp(-a)) for a>=0 and exp(a)/(1+exp(a)) otherwise. That is a reference, not a proposal to run fallback model layers on host CPU.

If the backend represents gate and up branch as affine integer codes, p_i = s_v s_u (q_v-z_v)(q_u-z_u), or coordinate/group-dependent scale products where supported. Requantization requires the ratio s_v s_u/s_p; reusing just s_v or s_u is incorrect dimensionally. A hardware-fused multiply cannot be accepted solely by output shape and operand dtype: verify exact scale conversion, saturation, and which stage the rounding happens at.

## Error decomposition

Given decoded approximations vhat=v+e_v and uhat=u+e_u,

    phat-p = e_v u + v e_u + e_v e_u.

The terms may cancel or reinforce. A single branch with large magnitude amplifies even small error on the other branch. If v=20, u=.03, e_u=.01 and e_v=.1, true p=.6 and approximate p=.804; an error of about 34% arises despite only 0.5% gate error and 0.01 absolute up error. At v≈0, absolute product error may be small but relative error ill-defined. Accuracy reports must distinguish near-zero absolute tolerance from significant-product relative tolerance.

At first order, gate-input error e_a produces e_v≈ f'(a)e_a, with SiLU derivative σ(a)+a σ(a)(1-σ(a)). Near a=0 derivative is one half; at a=2 it is roughly 1.09. At sufficiently negative a, the derivative can be negative; a monotone-on-all-reals approximation would be wrong. For GELU, f'(a)=Φ(a)+a φ(a), where φ is the standard normal density. Nonlinear approximation and integer rounding errors both matter, and a single average scalar error may conceal sign flips around small activations.

The down projection translates product error into residual error Δd=W_d Δp. Even large errors in coordinates carrying weak down weights might not dominate output, while errors in highly correlated product coordinates can add coherently. A conservative norm bound ||Δd||₂≤||W_d||₂||Δp||₂ is useful but often loose. Measure output delta and channel-specific contribution, retaining layer context.

## Two simple stress scenarios

Consider p range with one value 760 and others near 0.1. Under symmetric eight-bit scale 5.984, small products become zero. Sixteen-bit symmetric scale 0.0232 represents 0.1 by four steps, about 0.0928, which is better but still not exact. If both operands are individually quantized and moderate magnitude ranges preserved yet the product is requantized globally, precision can still collapse at the product boundary. Testing branch quantization alone therefore does not validate the fused path.

Conversely consider v=[-0.1,0.05,1,10], u=[10,10,0.5,0.1]. Products [-1,0.5,0.5,1] have modest range even though either branch is wide. Automatically promoting every gated MLP based on operand range can waste memory. A production planner should inspect both distribution and downstream error; selective precision must be supported by a documented device path, not assumed possible.

## Equalization without changing the nonlinear gate

An algebraic transformation can shift scales between the up branch and downstream projection. For invertible diagonal D, let u'=D u and W_d'=W_d D^-1. Then W_d'(v⊙u') equals W_d(v⊙u). This may redistribute outlier energy among intermediate channels and down weights. If up bias exists, it must be transformed with W_u under D. Track finite scaling and reject zero factors; extreme factors may cause weight range or accumulator problems elsewhere. This is not the same as arbitrarily rescaling gate preactivation a, because f(D a) is not D f(a) for SiLU or GELU in general. Any gate-branch transformation must preserve nonlinear semantics explicitly.

A joint rotation of both products generally does not commute with elementwise multiplication: R(v⊙u) is not (Rv)⊙(Ru). For a 45-degree rotation and v=u=[1,0], transformed product of rotated operands becomes [0.5,0.5], whereas rotating the original [1,0] gives [1/√2,1/√2]. This counterexample rules out an attractive but invalid optimization. Exact folded transformations on compatible linear boundaries remain viable research, as discussed in B06.

## Proposed fixture suite and stage gates

Use an operator-sized synthetic gate/up array spanning large negative, small negative, zero, positive and positive outlier values. Cross each with positive/negative up values and varying scales. Compute exact high-precision gate, decoded gate, decoded up, product and down projection. Compare the full nonlinear function at specific points and over dense small intervals, especially around zero. Check product zero when the up branch is zero; an affine zero point must not leak a constant. Sign inversion of up should negate product, before saturation and rounding effects. Swapping gate/up tensors should generally alter output; a fixture with distinct operands detects accidental swap.

Run equivalent fused and explicit product plans, holding quantization policy and input unchanged. Compare if both are supported; missing implementation is not a pass. Evaluate a held-out diagnostic set with stable per-channel outliers, transient token outliers, and benign distributions at the same intermediate width. Compare first bad stage, activation error histogram, reconstructed down result, downstream residual and logits. Promote only one boundary at a time, then test combinations. Ensure every materialized intermediate is included in estimated peak live memory. Native Mojo should use precise checked shape arithmetic, reject unverified mixed mode and report planned precision and semantic transform.

At the [Æsir pinned baseline](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229), propose an activation/gated-product contract independent of any particular compiler. Preserve ordinary source models; no DFC dependency, device modifications, or hidden CPU text inference fallback. The data in the external report are author's observations only.

Primary function reference: [Shazeer, GLU Variants Improve Transformer (2020)](https://arxiv.org/abs/2002.05202). All equations and numerical fixtures are independently derived here.
