# Uncertain host release: single attempt and revoked CPU access

Contract before code,2027-01-02 resumption. Parent:
`TASK_hailo10h_numerical_encoding_sources.md` and
`docs/HAILO10H_OWNER_NATIVE_SCOPE_2026-10-20.md`.

## Fixed target and observed defect

Broad ordinary UNMODIFIED source-model support100% remains fixed. Aesir owns
loading,representation conversion,semantics,operation lowering and native device
program/configuration generation in Mojo. All LLM execution stays Hailo-10H.
No DFC,outside compiler/machine,vendor-precompiled prerequisite,CPU/CUDA/cloud
forward or inference proxy. This slice repairs an existing transport owner's
host-memory lifetime;it does not qualify arithmetic or model execution.

On integrated parent763c7e6237ae99122a6c82c2c32466439ee24e0f,
`SocRpcStorage.release` keeps a nonzero address after failed munmap;destruction
can attempt munmap again and CPU ownership remains set. The old unpublished
parallel experiment is archived,NOT merged or promoted as verified. Its
before/after-effect evidence motivates this slice;current integrated behavior
must receive its own baseline and acceptance evidence.

## Authorized implementation

Change only the current `hailbru/soc_storage.mojo` owner as required. Preserve
integrated SocRpcLayout,legacy/aligned entry points,wire representation and
session/transfer/program ownership. Reuse the current owner;do not port the
obsolete parallel layout or duplicate its session policy.

Add an explicit durable host-release-attempt state. Set it and revoke CPU
ownership BEFORE the first actual munmap. Failed explicit release prohibits
another release syscall,CPU access and remapping of that address. Destruction
must retain uncertainty without retrying. A later lifecycle bookkeeping call
cannot restore CPU access. Successful release clears the owned address and
retains idempotent empty release. A fresh successful allocation may reset the
state only from empty storage. Existing unresolved-driver-mapping refusal still
precedes every host release.

A failure after an OS effect may mean the VMA is already absent. Describe the
retained logical address/uncertainty separately from actual retained memory;
never dereference it to decide. Do not claim hardware idle or remote cleanup.

Add original test-only Mojo/C/Python helpers as needed. All probes are anonymous
host memory or explicitly mocked driver calls. A before-effect host-munmap fault
must leave the real VMA live;an after-effect fault must really unmap then report
failure. Verify one release attempt,destructor behavior,revoked ownership,
read/write/zero/map refusal,successful/idempotent release and failed-finalization
retention for legacy and aligned boundary policies. Tests may deliberately set
CPU ownership true after failure to prove the durable guard independently.

Use real mmap/munmap/mincore/protection observations,full stdout/stderr/exit
pairs and PID/TID/fd/VMA generations. Numeric addresses are reusable:bind each
unmap count to the observed owning allocation,excluding earlier startup probes.
Never infer a syscall name from an opaque terminal trace record. Test-only
cleanup may release only a known-live test-owned VMA after the owner has ended;
it must not disguise a production retry.

## Qualification and publication

Before production edits,reverify/copy the actual frozen inputs below and build
current affected consumer baseline images. Derive the actual import closure,
including grouped control,transfer and program consumers;keep old test bodies.
Freeze final source/test/helper/compiler inputs and every new/affected/selected
or auxiliary linked image BEFORE acceptance. Zero new-source or changed-statement
warnings;preserve inherited warnings and every unsuccessful run. Independently
check actual system/UAPI facts;no new external inference/runtime dependency.

Run the new adversarial cases and affected legacy/aligned compatibility checks
with bounded child/process-group watchdogs. Preserve full comparisons and
negative evidence. Scope any inherited evidence to exact executable/helper SHA
and unchanged tested behavior;do not describe failed suites as passes. No
whole-repository or hosted-CI pass may be inferred from scoped tests.

Verify,commit,publish Hailo,verify exact remote head/tree,lease-FF main preserving
concurrent work,then sequential integration fetch/FF and verify both clean.
Continue actual compiler/numerical/configuration/placement/program/result gaps.

## Pre-code actual receipt

Private `host-release-guard-contract-2027-01-02`:1214 Mojo sources,101 Python
files under root tests/,the actual compiler,7 boundary copies,and172 HISTORICAL
qualified controls rehashed at their original source revisions. These controls
are not a newly built baseline of integrated main. The current baseline remains
a required next step before production edits.1328 files/151373972 bytes pinned
in `docs/evidence/hailo-resumption-2027-01-02/release-guard-contract-identities.json`.
Private manifest SHA-256:
`34ab619227c98217e151da586cd244dfd4bed219d002e1a955e30cd334931e92`.

NO physical Hailo child,DMA,RPC,program submission,activation,prepare/cancel,
reset/rebind or firmware/kernel/module change is authorized. No opcode,
descriptor-count formula,numerical configuration or model execution is added.
