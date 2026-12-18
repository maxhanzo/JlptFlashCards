# Private Cloudflare Fujie ASR deployment

This is a separate Wrangler Worker for the existing Fujie research service. It does not replace
the local Compose service in the repository root.

The Worker uses Cloudflare's Durable Object Container pattern. Every authenticated request uses
the named Durable Object instance fujie-asr, so successive cards reuse one container and one
loaded model while the instance remains alive. The Worker forwards the existing routes to the
container's port 8765; /recognize accepts one completed WAV with Content-Type: audio/wav.

The image is built from the existing Dockerfile with the repository root as its build context:

~~~text
Dockerfile:    ../../tools/fujie_prototype/Dockerfile
Build context: ../..
Deployment dir: cloudflare/fujie-asr
~~~

Cloudflare Containers require a linux/amd64 image. The Dockerfile now pins that platform while
remaining usable by the local Compose setup. It installs the CPU-only PyTorch and Torchaudio
wheels from the official PyTorch CPU index; the default Linux PyTorch index pulled CUDA/NVIDIA
packages into the old image.

## Image-size diagnostic

The first Wrangler build was preserved locally as `fujie-asr-cloudflare:diagnostic-before`.
Its `docker history` pointed to the pip-install `RUN` instruction, and filesystem inspection
found approximately 4.3 GB under `/usr/local/lib/python3.12/site-packages/nvidia` (CUDA,
cuDNN, cuBLAS, NCCL, and related packages). The corresponding exported layer was
`eee1563b267b` at 4,275,283,883 bytes. The model was not copied into that layer.

After switching to CPU-only wheels, the rebuilt image is available locally as
`fujie-asr-cloudflare:diagnostic-cpu`. Its Docker virtual size is 1,693,150,392 bytes and its
largest exported layer is 318,259,111 bytes. It contains `torch==2.10.0+cpu`, no NVIDIA package
tree, and no model weights. Cloudflare's configured `standard-2` instance has a 12 GB disk, so
the rebuilt image fits with substantial headroom. Do not retry the Cloudflare push until the
diagnostic image has been reviewed locally.

The exact local diagnostic build was:

~~~sh
cd <REPO_ROOT>
docker build --platform linux/amd64 \
  --file tools/fujie_prototype/Dockerfile \
  --tag fujie-asr-cloudflare:diagnostic-cpu .
~~~

The local smoke test used the existing authorized model snapshot mounted read-only and the
same API as the deployment. `AKI.wav` returned `kana: "ウ アキ"`, `hiragana: "うあき"`, and a
warm request latency of approximately 0.168 seconds. This was a Mac-local Docker test, not a
Cloudflare deployment test.

## Secrets

Create these only when you are ready to make the Worker available:

~~~sh
cd <REPO_ROOT>/cloudflare/fujie-asr
npx wrangler secret put FUJIE_HF_TOKEN
npx wrangler secret put FUJIE_EDGE_TOKEN
~~~

FUJIE_HF_TOKEN is a read-only Hugging Face token authorized for the gated model. It is passed
only at container startup and is not a Docker build argument. FUJIE_EDGE_TOKEN is the private
bearer token that protects the Worker endpoint. Do not commit either value or put them in
wrangler.jsonc, .dev.vars, the Dockerfile, or the image.

## Deploy

The exact deployment directory is:

~~~text
<REPO_ROOT>/cloudflare/fujie-asr
~~~

After Docker is running and the two secrets are configured, deploy with:

~~~sh
cd <REPO_ROOT>/cloudflare/fujie-asr
npx wrangler deploy
~~~

This command builds the existing Dockerfile using the configured root build context and deploys
the Worker and Container. Leave this command for the operator to initiate.

The fixed model configuration is:

~~~text
Model:    fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond
Revision: 90674f6e6d626fc8bad8f26ad01ccf74118f0c6f
Port:     8765
~~~

At startup the container uses the secret token to download that exact revision into its writable
ephemeral model cache, then calls Speech2TextCascadeOffline.from_pretrained(...) on the local
downloaded directory. The /health route returns 200 only after the model is loaded; while startup
is downloading or loading, the Worker sees connection failures or a non-ready response and keeps
retrying. The Worker forwards no audio until readiness succeeds.

## Authenticated readiness and smoke tests

Replace <WORKER_HOST> with the hostname printed by Wrangler and keep the token in the shell only
for this session:

~~~sh
export FUJIE_EDGE_TOKEN="<EDGE_TOKEN_VALUE>"
export FUJIE_ASR_URL="https://<WORKER_HOST>"

curl --fail --silent --show-error \
  -H "Authorization: Bearer ${FUJIE_EDGE_TOKEN}" \
  "${FUJIE_ASR_URL}/health"

curl --fail --silent --show-error \
  -H "Authorization: Bearer ${FUJIE_EDGE_TOKEN}" \
  -H "Content-Type: audio/wav" \
  --data-binary @<WAV_PATH> \
  "${FUJIE_ASR_URL}/recognize"
~~~

The smoke response should contain kana, hiragana, and latencySeconds. The Worker returns 401
before forwarding an unauthenticated request.

## DEBUG iPhone configuration

In the Xcode Run scheme, set:

~~~text
FUJIE_ASR_RECOGNIZER=fujie
FUJIE_ASR_URL=https://<WORKER_HOST>/recognize
FUJIE_ASR_TOKEN=<EDGE_TOKEN_VALUE>
~~~

The DEBUG Fujie adapter sends Authorization: Bearer <FUJIE_ASR_TOKEN> with each WAV. The
expected card answer stays on the phone and is never sent to Cloudflare. Keep the local Compose
configuration available for comparison by using its existing URL
http://<MAC_LAN_IP>:8766/recognize and the same app selector, with the token variable omitted
only if the local endpoint is not protected.

## Local validation without deployment

From this directory, validate the Wrangler configuration without publishing:

~~~sh
cd <REPO_ROOT>/cloudflare/fujie-asr
npx wrangler deploy --dry-run
~~~

This still requires Docker because Wrangler builds a Dockerfile image. It does not download the
Hugging Face model during the image build; the model download happens only after the container
starts with FUJIE_HF_TOKEN. For a local API smoke test, keep using the root Compose service and
its http://127.0.0.1:8766/recognize route.

The authoritative local setup remains
[tools/fujie_prototype/README.md](../../tools/fujie_prototype/README.md).
