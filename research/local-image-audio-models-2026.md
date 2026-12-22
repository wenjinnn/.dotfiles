# Local image and audio models for the RX 7800 XT

**Research date:** 2026-12-22. **Host:** NixOS, RX 7800 XT (`gfx1101`, 16 GiB VRAM), Ryzen 7 PRO 8845HS, about 22.8 GiB RAM. Existing setup: Strata 0.2.36 with Qwen4-35B-A3B; Pi advertises text/image input. This is source research, not a benchmark on this host.

## Short recommendations

- **Image generation in the existing Strata service:** Qwen-Image-2.1-Turbo. Strata 0.2.36 has a built-in HIP image path and serializes image/chat GPU work. For 16 GiB, start at Q6_K, 1024×1024, one image, with the text engine unloaded during image generation; reduce to Q4_K_M if memory is insufficient. Model-file sizes are not peak VRAM measurements. The official model is **not verified as uncensored** and is covered by the Qwen Research License, not Apache 2.0.
- **Lower-filtering image exploration outside Strata:** Z-Image-Turbo is a practical 16-GiB candidate; its official card says it fits 16 GB, and AMD publishes a ComfyUI guide. Community NSFW variants exist, but their labels are not an audited guarantee and they are not a drop-in replacement for Strata's pinned image files. Chroma1-HD is another candidate: its developer lineage explicitly claims uncensored intent, but 8.9B weights need quantization/offload on this GPU and the claim is not independently verified.
- **Speech recognition:** Whisper large-v3-turbo through whisper.cpp with HIP is the lowest-risk AMD route; whisper.cpp documents gfx1101. Qwen3-ASR-1.7B is a useful multilingual/Chinese-focused alternative, but its exact ROCm performance on this host is untested.
- **Speech synthesis:** Qwen3-TTS 1.7B for expressive multilingual speech and consensual voice cloning; Kokoro-82M on CPU for simpler narration. Neither has a verified blanket “uncensored” guarantee. Check PyTorch/ROCm dependencies rather than assuming CUDA-oriented examples work unchanged.
- **Music generation:** ACE Music v1 Flash is the current local-first candidate with AMD Linux ROCm routes; ACE-Step 1.5 2B Turbo is an MIT-licensed fallback with ROCm instructions. Neither is benchmarked on this exact RX 7800 XT. Audio services need separate Pi tools/extensions; Strata's chat provider is not an audio endpoint.

## Filtering and licensing

“Open weights,” “no cloud moderation,” “permissive license,” and “uncensored behavior” are different properties. Qwen-Image-2.1-Turbo has no official uncensored guarantee. Strata's local image endpoint does not add an external safety checker, but the model may still have learned refusals. The community [AtomicChat Qwen-Image-2.1-Turbo-Uncensored GGUF](https://huggingface.co/AtomicChat/Qwen-Image-2.1-Turbo-Uncensored-GGUF) changes the Qwen3-VL-8B prompt encoder's refusal direction; it does **not** change the image denoiser. Its card reports a chat refusal-rate reduction from 88.9% to 1.2%, while a small 45-prompt, one-seed image test found no output differences. Treat those as maintainer claims, not an independent audit or proof of image-level de-censorship. Its encoder is labeled Apache-2.0, but the paired Qwen-Image denoiser remains under the Qwen Research License. Strata's installer pins its encoder file, so using this variant needs a separate/manual sd.cpp setup or a deliberate module extension.

**Qwen-Image-2.1-Turbo vs Z-Image-Turbo:** both are distilled, fast models with 8 denoising steps/NFEs. Qwen's card emphasizes typography, posters/UI layouts, multi-reference composition, and image transformations; its Strata wrapper exposes a narrower text-to-image endpoint. Z-Image-Turbo is a 6B model with an official 16-GB target and Apache-2.0 license, making it a lighter, simpler independent ComfyUI/sd.cpp candidate. These feature claims do not establish a universal quality winner; prompt type and exact quantization matter, and no RX 7800 XT side-by-side benchmark was found.

Qwen-Image-2.1-Turbo is under the **Qwen Research License**; read the license for the intended use. Z-Image-Turbo is listed as Apache-2.0. Qwen3-ASR and Qwen3-TTS are Apache-2.0. ACE Music v1 Flash has Apache-licensed code but separate model-weight terms; ACE-Step 1.5 is MIT-licensed. Review weight licenses before redistribution or commercial use. Voice cloning should be consensual.

## Integration facts

Strata 0.2.36 documents optional image generation via `POST /v1/images/generations`, using Qwen-Image-2.1-Turbo and a separate `sd-cli` engine. Image and chat jobs take turns; the `unload` GPU policy saves conversation state, stops the text engine, runs the image job, and restores the text engine afterward. For this host, a conservative first configuration is `--image-backend hip --image-quant Q6_K --image-gpu-policy unload`, 1024×1024, batch one. Strata's built-in installer pins its own image files; do not assume arbitrary AtomicChat/custom GGUFs can replace them.

Pi's current model entry declares text/image **input**, not audio or image-generation output. Image or audio generation/recognition should be exposed through a separate tool or extension. No Nix/service changes are made by this note.

## Sources

- [Strata v0.2.36 image docs](https://github.com/Niko1221/Strata/blob/v0.2.36/docs/IMAGES.md)
- [Qwen-Image-2.1-Turbo model card](https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo) and [license](https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo/blob/main/LICENSE)
- [Z-Image-Turbo model card](https://huggingface.co/Tongyi-MAI/Z-Image-Turbo) and [AMD ComfyUI guide](https://developer.amd.com/playbooks/comfyui-image-gen/)
- [Chroma1-HD](https://huggingface.co/lodestones/Chroma1-HD); the uncensored wording is the developer's claim, not an independent audit
- [Whisper large-v3-turbo](https://huggingface.co/openai/whisper-large-v3-turbo), [whisper.cpp AMD ROCm support](https://github.com/ggml-org/whisper.cpp#amd-rocm-gpu-support)
- [Qwen3-ASR](https://github.com/QwenLM/Qwen3-ASR), [Qwen3-TTS](https://github.com/QwenLM/Qwen3-TTS), [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M)
- [ACE Music v1 Flash](https://github.com/ACE-Music/ACE-Music-V1-Flash), [ACE-Step 1.5](https://github.com/ACE-Music/ACE-Step-1.5)
