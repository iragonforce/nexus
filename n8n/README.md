# n8n · Nexus

This branch tracks reviewed, **non-secret** configuration and workflow exports for n8n on Nexus. The private `iragonforce/ops` repository and live host remain authoritative for deployments. This GitHub repository is public; never commit an API token, private key, n8n credential, complete environment file, or unsanitized workflow export.

## Verified integration (2026-12-08)

- n8n container `n8n` is healthy after a Compose override that maps `tensor.home.arpa` to `192.168.1.3`.
- `NODE_EXTRA_CA_CERTS` points to the **mounted public** Homelab CA certificate on Nexus. The certificate itself is not committed here.
- HTTPS POST to `https://tensor.home.arpa/v1/notifications` from the n8n container returns `401` without authorization, proving routing, hostname resolution, valid TLS trust, and the Tensor endpoint are working.
- The Tensor notification API has accepted a valid remote notification from Nexus, which appeared in SwayNC when Do Not Disturb was off.

## Existing Photon → Tensor workflow

**Pending**: The existing n8n GitHub webhook workflow that sends notifications to Photon has not yet been exported or modified for dual delivery. Do not replace it with an invented template. Preserve its existing node IDs, connections, trigger, and Photon branch.

After inspecting the live workflow, add a **parallel** HTTP Request node that POSTs JSON to `https://tensor.home.arpa/v1/notifications`, uses n8n-managed Bearer/Header Auth credentials, sets `source` to `n8n/github`, and uses the GitHub delivery ID as `dedupe_key`. Configure isolated error handling so a Tensor outage does not interrupt Photon.

Publish only a sanitized workflow JSON export after reviewing all node parameters, headers, URL query strings, credential references, pin data, and other fields for sensitive values. Test active workflow delivery before treating the export as a working snapshot.

## Files

- `docker/stacks/n8n/compose.override.yaml`: reviewed, non-secret snapshot of the already deployed Tensor DNS/CA trust override.

## Manual preflight

On Nexus, inspect the live Compose config with `sudo docker compose config --quiet` in `/srv/containers/compose/n8n`. Check that the reviewed override matches the live file before importing changes. The private `/srv/containers/compose/n8n/certs/homelab-root.crt` mount is required; no certificate or secret is included here.
