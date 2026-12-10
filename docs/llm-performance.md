# Local LLM performance (Ollama / llama.cpp)

Measured 2026-12-10 on the UX3607OA (Snapdragon X2 Elite: 18 cores in three
clusters, 6 @ 3.6 GHz + 12 @ 4.45 GHz; Adreno X2-85; 46 GB RAM), Debian 13,
Ollama 0.40.21, llama.cpp b12973+. Model: a 26B IQ4_NL GGUF (16.4 GiB) with a
small speculative "draft" model attached by its Ollama manifest.

## Result: 5.9 → 22–23 tokens/s with two settings

| Setup (Ollama, CPU) | Generation (tok/s) |
|---|---|
| Defaults (18 threads, draft on) | 5.9 |
| `num_thread 12` | 10.2 |
| **`num_thread 12` + `draft_num_predict 0`** | **22–23** |

Make them the model's defaults with a Modelfile. The new model reuses the same
blobs and keeps the original's renderer, parser, vision and tools:

```bash
printf 'FROM mymodel\nPARAMETER num_thread 12\nPARAMETER draft_num_predict 0\n' > Modelfile
ollama create mymodel -f Modelfile
```

### 1. Use 12 threads, not 18

Ollama starts one thread per core. On this chip, generation collapses once the
slower 3.6 GHz cluster joins in:

| Threads | Prompt (tok/s) | Generation (tok/s) |
|---|---|---|
| 8 | 43.5 | 15.1 |
| 12 | 50.4 | **15.3** |
| 16 | 52.3 | 5.1 |
| 18 | 56.6 | 2.1 |

(`llama-bench`, CPU, pp256/tg64.) Prompt reading still scales a little past
12, but generation, the part you wait on, falls apart.

### 2. Turn the speculative draft off

The manifest's draft model ran at 24% acceptance (30 of 122 drafted tokens
accepted). With `draft_num_predict 4` generation was *slower* (9–11 tok/s), and
`/api/chat` sometimes returned empty content. With `draft_num_predict 0` it
generated correct answers at 21.7–22.9 tok/s.

## The GPU (Vulkan / turnip) isn't worth it yet

Ollama's arm64 Linux build ships no Vulkan backend. Building it from the
matching source (`cmake -DOLLAMA_LLAMA_BACKENDS=vulkan`) works, and Ollama sees
the GPU once `OLLAMA_IGPU_ENABLE=1` is set (otherwise it logs *dropping
integrated GPU*). Upstream llama.cpp with `-DGGML_VULKAN=ON`:

| Setup | Prompt (tok/s) | Generation (tok/s) |
|---|---|---|
| CPU, 12 threads | 38.1 | **14.9** |
| Vulkan, all layers, no mmap | 44.5 | 2.6 |
| Vulkan + flash attention | 46.7 | 2.8 |
| Vulkan, mmap | 44.4 | 2.7 |

`ggml_vulkan` reports `int dot: 0 | matrix cores: none` for the X2-85 on Mesa
26.1, so 4-bit weights go through slow shader paths. Memory isn't the limit:
the Vulkan heap is 34.9 GiB, about 75% of RAM, and isn't a small "VRAM" carve-out.
Revisit when turnip gains integer dot products.

Other engines: Qualcomm's OpenCL backend for Adreno needs their proprietary
driver (Android/Windows only). The Hexagon NPU backend would need the Hexagon
SDK and signed DSP libraries on Linux. llama-server itself is 30–50% faster
than Ollama at equal threads, but this model's chat format and reasoning
parser live in Ollama, so llama-server returned empty replies.

## Gotchas

- Benchmark on an idle machine. A kernel build in the background turned 15
  tok/s into 0.1–0.4.
- Don't run two engines with the same 16 GB model at once without swap; the
  OOM killer will pick something.
- With `think: "none"` this model still spends some hidden tokens; a 60-token
  limit can end before any visible content.
