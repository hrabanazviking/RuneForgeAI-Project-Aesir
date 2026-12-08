# ORACLE REGISTRY -- A-110 renewal (F16-140)

The registry as code is `extensions/gemma4/oracle_registry.hpp`:
22 fixture pins (file name, SHA-256, bytes, oracle backend),
10 raw-prompt pins plus the long_conversation file pin, and the
renewal build hash. Its checks (`CheckFixture`, `CheckRawPrompt`,
`LooksTemplateRendered`) are exercised by the standing battery
citizen `gemma4.oracle_hygiene`, including the template-wrap drill:
the prose prompt rendered through the real ChatTemplate and
presented as raw is caught and named.

- Renewal build: Ugla main `a3bf17b354645699d91d5b5214f3ad2f7d82c707`
- Method: `sha256sum` on purpleraider for every file below;
  symlink fixtures pin their target file. All pins that also
  appear in FIXTURES.md (F16-003) agree byte-for-byte.
- Raw-prompt hashes are SHA-256 of the RAW prompt bytes (A-110);
  template-rendered bytes are a comparator artifact, never a pin.

| Fixture | SHA-256 |
|---|---|
| gemma4-e4b-heretic-housetuned.F16.gguf | `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3` |
| gemma4-e4b-heretic-housetuned.Q8_0.gguf | `dad677cd492c0888d9a15f52a67b2e5a7a57e88805bdbac2b3d3e33523fc351e` |
| gemma4-e4b-heretic-housetuned.Q4_K_M.gguf | `1851c85562830bb01cb8cf6109bc26475cab9eb13ac69180c80394449a829372` |
| gemma4-e4b-heretic-housetuned.Q5_K_M.gguf | `4d83e4ee912a9fa3a90c9f1108610087e354a4781dd2fb19a1cfe2c3f8aa4087` |
| gemma4-e4b-heretic-housetuned.Q6_K.gguf | `9c9d64d98ea437f79e0e976e21ec6197b0d1c928415df174640aa66c3dc4cffe` |
| mtp-gemma-4-E4B-it.Q8_0.gguf | `b6a723115efa510d3b3215db1e26790dae84cd08c2134a764f3d194f1f0c3376` |
| gemma-4-26B-A4B-it-heretic.Q8_0.gguf | `1f2e89b8382fd2182ef3a7e15a5cf272722f767a8a08a58dd69ae36c52edbf1c` |
| mtp-gemma-4-26B-A4B-it.gguf | `6326fb9f5e487aa8dcdd313a091e3c67724cb2a666ec3b7d2895b5b26d93ed1b` |
| mmproj-gemma-4-E4B-it.BF16.gguf | `ee01cba03fd9c71ea2ea722225d24a84f72e7197714367e550ef705ef8851bc6` |
| mmproj-gemma-4-26B-A4B-it.BF16.gguf | `41926ed5f1403cf5add23b0684992805ea6f97253096132e769e65646b8cef9d` |
| gemma-4-E4B-it-ultra-uncensored-heretic.Q8_0.gguf | `9901800b396bb9cc33677f3681016cf7d5ed4a6d319de686a9e5357e8365707c` |
| stories260K.F16.gguf | `57a81ed1c8b032ba29319eae80c3e568dbb5a16ce665a09da1a0efe2e4eb69e3` |
| synth512.F32.gguf | `3d699c2a61f27aaf479e0e5df8d82d090d542e05ffa18990ee3c9f21d562174c` |
| zen-4b.i1-IQ3_XXS.gguf | `1a6786f22a3cd430371200ef616d939aec329be5e33f110774aec75e549eccc3` |
| zen-4b.i1-IQ1_S.gguf | `ca06b6096738974d60eb2824727806c2cd86d60faf6be443044c6aebce3ba413` |
| zen-4b.i1-IQ2_S.gguf | `b0042f5a995669f3687cb5768fcd6ac4c9d4cdf917485f18c553fdadf050a7d6` |
| zen-4b.i1-IQ2_XS.gguf | `e79ead408b6320ca17ca882fc96a41a34d0e8303b06300ad098009357d6b006c` |
| zen-4b.i1-IQ2_M.gguf | `d5ba2657a99a43003129edd983f76360f5072691d84b73e742d08bb3619f76b1` |
| zen.F32ref.gguf | `68c0c721751100a5c6f858ecf7f236717e948ed7271ff2c46625c57463f900f0` |
| Ministral-3-3B-Instruct-2512-Q4_K_M.gguf | `9ed150d4367e68df0ac8e1540f6ddc65b42d0ee26378329d1ecbca60f93fc5f8` |
| SmolLM2-1.7B-Instruct-heretic.i1-IQ2_M.gguf | `71b43b8bdfa92496df78834484393ade3199d8ec0c74a38849a593a27cddad9d` |
| SmolLM2-1.7B-Instruct-heretic.i1-IQ1_S.gguf | `ba83f02cffb22ff1d7f93d57b4276d187e8159f3e54e2154fc03ca2864e16559` |

Full per-fixture byte sizes and backends: `oracle_registry.hpp`.
Prompt pins (raw): prose, code, long, repeat (the F16-112 class
set); sky, autumn, lighthouse_lens, lighthouse_keeper (the
target_test set); snapshot_ship90, snapshot_harbour60 (the
programmatic snapshot prompts); long_conversation.txt by file hash.
