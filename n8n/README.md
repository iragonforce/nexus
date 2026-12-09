# n8n notifications · Nexus

This public `n8n` branch documents the **non-secret** configuration of the live n8n notification workflow on Nexus. The deployed host and its private operations configuration remain authoritative. Never commit live n8n exports, credentials, API keys, webhook secrets, or environment files to this repository.

## Deployment status (verified 2026-12-08)

**Working:** The active workflow **GitHub Notifications - Delivery Test** (`5b0881870f325f980705`) has 12 nodes. Tensor was added as a third parallel HTTP notification destination. The user confirmed that notifications appear on the Tensor desktop.

| Route | Destinations |
| --- | --- |
| Manual Trigger → Prepare Test | Telegram, Photon, Tensor |
| GitHub Webhook → HMAC/signature verification → formatting → delivery deduplication | Telegram, Photon, Tensor |

- The live API update returned an active workflow with **12 nodes**. A later title-only update was verified active with version `52fd87c5-ddf1-4b3d-a917-9cbb1e46043c`; all connections remained unchanged.
- All 11 original nodes and their parameters were verified unchanged; the two existing fan-out connections were extended with the Tensor node.
- Tensor HTTP Request uses `POST https://tensor.home.arpa/v1/notifications`, title **`Github`**, `source=n8n/github`, message/text body, `deliveryId` as `dedupe_key`, and isolated error handling (`continueRegularOutput`).
- Tensor node uses the n8n **Tensor Notification API** credential of type `httpHeaderAuth`. Its header value is an encrypted runtime copy of **BWS** secret `TENSOR_NOTIFY_API_TOKEN` in the `automation` project. **BWS remains the source of truth.** Automatic rotation/synchronization to n8n has **not** been configured; changes to the BWS token must be explicitly propagated.
- n8n's HTTPS egress to Tensor uses `tensor.home.arpa → 192.168.1.3`; the container trusts the mounted homelab public CA through `NODE_EXTRA_CA_CERTS`. The corresponding non-secret Compose override is stored in `docker/stacks/n8n/compose.override.yaml`.
- The temporary workflow rollback copies were explicitly removed after successful notification testing at the user's request. GitHub's sanitized graph is **not** a complete recovery export.
- The user confirmed notification delivery on Tensor. The `--published` CLI export comparison suggested previously was **not** independently performed; do not label it verified.

## Checkmk alert delivery (deployed 2026-12-08)

The active workflow **Nexus | Checkmk Alerts (CLI)** (`1d7ca803a0da29ea3e069202`) was extended from 3 to **4 nodes**. Its **Format Alert** now feeds **Send Telegram** and **Send Tensor** in parallel. The live API update returned active status and version `8fa75746-a792-4826-962e-6da9d296d163`, with all original nodes and connections verified unchanged.

- `Send Tensor` posts to `https://tensor.home.arpa/v1/notifications` using `Tensor Notification API` (same encrypted n8n credential backed by BWS `TENSOR_NOTIFY_API_TOKEN`).
- Non-secret payload: title **`Checkmk`**, body `={{ $json.text }}`, source `n8n/checkmk`, urgency `normal`, expiration **3000 ms**.
- Errors on the Tensor path use `continueRegularOutput` to avoid disrupting Telegram delivery.
- The existing Checkmk-to-Photon path is separate from this n8n workflow; it was not changed.
- **Next validation:** the deployment graph and API state were verified, but an actual newly generated Checkmk notification has **not yet been confirmed** on Tensor. Do not treat the structural check as an end-to-end delivery test.
- Safe reference: `n8n/workflows/checkmk-alerts-graph.json`. Like the GitHub graph, it contains no live webhook URLs, private formatter code, or credential values.

## Repository files

- `n8n/workflows/checkmk-alerts-graph.json` — non-secret Checkmk-to-Telegram/Tensor live-graph snapshot; not importable.
- `n8n/workflows/github-notifications-graph.json` — sanitized snapshot of node **names, types, edges, and non-secret Tensor parameters**. It is **not** an importable n8n workflow and deliberately excludes original node parameters, credential references, pin data, and secrets.
- `n8n/scripts/prepare-tensor-workflow.py` — historical **offline preparation** helper for adding a *disabled* Tensor node to a private **pre-Tensor** export. **Do not run against the current 12-node live workflow**; it refuses to create a duplicate. It does not deploy changes or attach credentials.
- `docker/stacks/n8n/compose.override.yaml` — reviewed, non-secret snapshot of Tensor DNS and CA trust additions.

## Security / maintenance

The GitHub webhook signature check and delivery deduplication remain upstream of all notification fan-out branches. n8n's `Tensor Notification API` is an encrypted Header Auth credential associated with the workflow's project; BWS stores the authoritative API token. Never print the credential or run `n8n export:workflow` output into this public Git tree.

After token rotation, update the n8n encrypted runtime credential from BWS and verify the notification endpoint before assuming delivery still works. The rollback file is sensitive; keep permissions restricted. Both temporary GitHub notification rollback snapshots were removed at the user's request; this public graph is not a recovery export.

## Local inspection

On Nexus, inspect the live Compose setup from `/srv/containers/compose/n8n` using `sudo docker compose config --quiet`. Public documentation here does **not** replace the deployed Compose configuration or private source-of-truth files.
