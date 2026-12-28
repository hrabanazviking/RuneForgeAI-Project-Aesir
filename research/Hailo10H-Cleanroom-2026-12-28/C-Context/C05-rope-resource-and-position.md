# C05 — Rotary position resources, head widths, and absolute-position fidelity

**Sága | RuneForgeAI Research Skald — 2026-12-28.** Proposed independent mathematical contract; no physical validation of new device functionality performed.

## Evidence and why this belongs in native source translation

The independent compiler study found that rotary resource input widths differed between Q and K when the model has grouped-query attention. Runtime-provided vectors were already repeated for their respective head counts, while the parsed graph redundantly duplicated them. The authors report correcting the declarations and tiling, restoring a numerical comparison in emulation, and recovering matching position dependence on hardware. See [RoPE input width finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/rope-input-widths.md), [input contract](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/terminology.md), and [diagnostic helpers](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/runtime/diagnostics/runtime_inputs.py). The evidence concerns the specific comparison runtime and model; it does not establish arbitrary model position-rule support.

Aesir's [source execution progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) retains broad support as its fixed target. An explicit, architecture-derived position descriptor must travel from ordinary source config to mathematical operations and only then to the supported numerical backend. A successful external compilation is a comparator, not a dependency.

## Rotary mathematics

For an even rotary dimension R and conventional base theta>0, define angular frequency omega_i=theta^(-2i/R) for i=0 through R/2-1. At position p, phi_i=p*omega_i. Under interleaved pair convention, adjacent coordinates (x_2i,x_2i+1) are transformed by the matrix

    [ cos(phi)  -sin(phi) ]
    [ sin(phi)   cos(phi) ]

Under half-split convention, pair coordinates i and i+R/2 are rotated instead. Both can describe the same mathematical rotary modes given the appropriate coordinate permutation and transformed projection weights, but their formulas cannot be substituted blindly. R may be smaller than D, the complete head dimension; remaining channels are identity, not zeros. Any model-specific scaling, theta changes, nonlinear position mapping, multimodal positions, relative biases or extended-context recalibration must be represented separately rather than inferred from a nominal model family.

An important invariant is norm preservation for exact rotation: ||RoPE(p,x)||_2 = ||x||_2. Another is the relative-position dot product for same frequencies and convention: R(p)^T R(q)=R(q-p). This gives <R(p)u,R(q)v>=<u,R(q-p)v>. If both query and key positions shift by the same constant, their dot product remains unchanged when the rule is linear and fixed. This is not true in general for position interpolation dependent on full sequence length or non-RoPE bias terms. Translate those into independent semantics and tests.

## Head and channel layout

Let Q=6 query heads, H=2 KV heads, rotary R=4, complete head dimension D=8. A mathematical resource of cosine values may store two unique frequencies per position, or four logical cosine entries if repeated across rotary pair coordinates. In the latter representation, a Q-expanded cosine row has Q*R=24 entries, and a K-expanded cosine row H*R=8. If the declared buffer is a head-expanded tensor rather than a per-position table, passing only eight entries from the key resource to a query consumer expecting 24 entries is a shape and semantic error.

The half-split arrangement for frequency pair cosines c0,c1 is [c0,c1,c0,c1], repeated by head. For adjacent pair layout it is [c0,c0,c1,c1]. Both have index cardinality four. A validation vector (1,2,4,8) at p=3 and theta=100 should distinguish layouts because all rotated pairs involve nonidentical channels. Choosing p=0 only yields identity and cannot discriminate frequency or pairing defects.

Worked rotation with R=4, theta=100: omega0=1, omega1=0.1. With x=(1,2,4,8) under half-split, rotate (1,4) by 3 and (2,8) by 0.3 radians. cos(3)≈-0.98999 and sin(3)≈0.14112, producing first pair about (-1.55447,-3.81885). The second pair becomes about (-0.45349,8.23373). The transformed stored order is about (-1.55447,-0.45349,-3.81885,8.23373), preserving squared norm 85 within rounding. A mistaken interleaved rotation will differ substantially even though it too may preserve norm. Hence norm tests prove only orthogonality, not coordinate convention.

## Absolute positions and cached keys

For an ordinary model that caches already-rotated K(q), the cache must retain the absolute q under which a key was produced. A slot index q mod C is a storage address, not a rotary position. When q=C+1 reuses slot 1, computing rotation at 1 rather than C+1 would change relative scores. The defect emerges at wrap only and is particularly easy to miss in short demonstration runs.

Another design may cache unrotated keys and apply position transformation when reading them. The two strategies are mathematically equivalent only if the reader applies each key's own correct position and follows the same precision plan. Rotating on read adds operations or uses distinct existing kernels, and retaining already-rotated keys avoids repeated rotation but can complicate dynamic position scaling. A length-dependent scaling policy that changes existing frequencies must either preserve previous transformation semantics as defined by the model or update/rebuild retained keys using a proven conversion. Never silently use one set of frequencies for earlier keys and another for queries unless that is the reference's intended function.

Position integers should stay in checked logical arithmetic until an explicit numeric conversion. Floating point representation can lose distinction between neighboring sufficiently large integer positions. Even well before that limit, calculating large phase angles at low precision may distort sine/cosine; compare maximum angle and range-reduction errors for the supported context sizes. A resource generated through higher precision host scalar math is not CPU inference fallback, but still requires defined precision transfer and supported device computation.

## Tests and evidence gates

- At zero position, all supported rotary modes produce identity (unless model specifies a different origin). Then select nonzero and negative relative differences to discriminate sign and pair convention.
- Use a partial rotary dimension, unequal KV and query heads, and no GQA (Q=H) control. Confirm untouched channels exactly retain values.
- Construct two independent head vectors to detect tiling accidentally repeated at element rather than whole-head level.
- Compare the relative-dot-product invariant against known expected values for q-p from -C to +C, under the appropriate fixed mode.
- Shift positions together and check invariance only for the declared fixed-frequency rule; separately test length-dependent scaling against model-specific reference.
- Exercise absolute positions across ring wrap, prefix reuse, chunk boundaries and reset. A reset must restore the model's position origin, not only clear cache bytes.
- Compare rotations before and after encoding boundary at near-zero and extreme scale values; log absolute and angular differences alongside task-level logits.

Native physical evidence should include the exact architecture/position descriptor and observed outputs on actual silicon through the supported interface. Host trigonometric checks validate only the formula. Open questions include which numerical precision and position-resource formats the native public interface supports, which model-specific position variants can be lowered, and whether the hardware can serve both Q and K expanded widths without redundant operations. Unknown cases require explicit refusal, not an external compiler requirement or unannounced CPU model execution.


A separate resource audit should verify that frequency count, head group count and row count multiply to exactly the declared buffer length, including byte alignment. If the same resource serves both sine and cosine computations, each consumer still needs its declared logical coordinate map and conversion precision. Changing a resource fingerprint invalidates any reuse of cached transformed keys unless compatibility is proven.
