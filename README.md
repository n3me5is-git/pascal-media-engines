# Pascal media engines

Windows x64 CUDA 12.4.1 builds for compute capability 6.1, including the GTX 1070 Ti. The [build workflow](.github/workflows/build-pascal.yml) checks both engine DLLs with NVIDIA's `cuobjdump` before publishing a candidate.

| Package | Engine | Model families covered here |
|---|---|---|
| `audio-win-x64-cuda124-sm61.zip` | [Audio.cpp v0.9.6](https://github.com/0xShug0/audio.cpp/tree/04a37f2e80ff2dbcdd84cc67848a970bd02a73e0) with the [local patch](patches/audio-cpp-v0.9.6-tts-reuse.patch) | Zonos3 Mini, VoxCPM2 |
| `ocr-win-x64-cuda124-sm61.zip` | [llama.cpp b12931](https://github.com/ggml-org/llama.cpp/tree/cdaf1d9e8741c7e859ff88ed99d737737d3e2a64), with CUDA architecture pinned at build time | MiniCPM-OCR 1.0, optional DSpark |
| `shared-cuda124-win-x64.zip` | NVIDIA CUDA redistributable DLLs | Shared dependency of both engine archives |

## Release status

| Engine | Deployment status | Build trace |
|---|---|---|
| Audio.cpp for Zonos3 Mini and VoxCPM2 | Current TTS package. The Zonos incremental mask remains opt-in. | [Windows package and SHA-256 files](https://github.com/n3me5is-git/pascal-media-engines/releases/tag/candidate-47571155611) · [successful CI](https://github.com/n3me5is-git/pascal-media-engines/actions/runs/47571155611) · [exact source patch](https://github.com/n3me5is-git/pascal-media-engines/blob/728c737e68079b654138b75f58d550ae79883270/patches/audio-cpp-v0.9.6-tts-reuse.patch) |
| llama.cpp for MiniCPM-OCR and DSpark | Experimental. Use the same binary without a draft as the OCR control. | [Windows package and SHA-256 files](https://github.com/n3me5is-git/pascal-media-engines/releases/tag/candidate-47571155611) · [pinned build recipe](https://github.com/n3me5is-git/pascal-media-engines/blob/728c737e68079b654138b75f58d550ae79883270/.github/workflows/build-pascal.yml) |

Both packages point to recipe commit `728c737e68079b654138b75f58d550ae79883270`. The MiniCPM package uses upstream llama.cpp source directly. Its Pascal changes are build settings and packaging, and DSpark is implemented upstream. The Audio.cpp patch applies with `git apply --check` to the upstream commit listed above. See the [Pascal engine inventory](https://github.com/n3me5is-git/pascal-inference-engines/blob/main/docs/engine-inventory.md) for the other engines.

## Install

From [Releases](../../releases), download the engine, shared runtime, and SHA-256 files from the same candidate. Verify each archive with `Get-FileHash -Algorithm SHA256`. Extract each engine into its own folder and the shared runtime into a sibling folder. Add that runtime folder to the serving process's `PATH`, or extract a copy of the runtime alongside the engine's DLLs. The machine needs a driver that supports CUDA 12.4. The upstream engine licenses, build revision and CUDA architecture listing ship in the binaries.

## MiniCPM OCR

Use the [OpenBMB deployment guide](https://github.com/OpenBMB/MiniCPM-OCR/blob/main/docs/llamacpp_deploy.md) for the model files and the local recognition server. Start with `MiniCPM-OCR-1_0-Q8_0.gguf`, the F16 4× projector, `--n-gpu-layers 99 --flash-attn on --ctx-size 8192 --parallel 1`. For DSpark add the matching Q8_0 draft and `--spec-type draft-dspark --spec-draft-n-max 15 --gpu-layers-draft 99`. The MiniCPM SDK separately handles page layout, cropping and Markdown assembly. Pin the SDK, layout model, documents and server settings across comparisons. Verify draft acceptance in the server logs and compare page latency, extracted text and table structure.

## Zonos3 Mini and VoxCPM2

Use [Audio.cpp's server documentation](https://github.com/0xShug0/audio.cpp/tree/v0.9.6/docs) and its model specifications. Set the server backend to `cuda`, allow one loaded model and bind to loopback during testing. The same binary accepts both families via `/v1/audio/speech`.

- **Zonos3 Mini** uses the upstream full-mask path by default. Set `AUDIOCPP_ZONOS3_INCREMENTAL_MASK=1` before starting the process to update a single mask entry during consecutive steps of single-slot decode. The first step and non-consecutive positions upload the complete mask.
- **VoxCPM2** reuses the diffusion schedule in each generator. It caches the time and delta embeddings for schedules of up to 32 steps, and computes those embeddings as needed for longer schedules. The math and number of denoising steps are unchanged. `perf_mode=cuda_perf` and `mem_saver=false` are separate upstream session settings.
- **CUDA graphs on Pascal** retain the upstream default. The upstream `GGML_CUDA_GRAPHS_PRE_AMPERE=1` opt-in can be measured separately.

For TTS compare the same voices, prompts, seeds and synthesis parameters. Record cold and warm HTTP latency, generated audio duration, real-time factor and output parity. Use a single GPU workload at a time. A native CUDA code listing and a CI smoke test establish packaging and compatibility only. Measure performance on the actual device.

