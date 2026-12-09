#!/usr/bin/env python3
"""Prepare a non-disruptive Tensor notification branch from an n8n workflow export.

This program NEVER updates the running n8n instance or publishes secrets.
Private patched workflow is complete; public manifest omits all existing
node parameters and credentials. The private file must not be committed.
"""

import argparse
import copy
import json
import os
from pathlib import Path
import stat
import sys

WORKFLOW_ID = "5b0881870f325f980705"
TARGET_NAME = "Tensor"
NODE_ID = "d821c3fa-6f40-4dd3-8708-24557a734d0c"

TENSOR_NODE = {
    "parameters": {
        "method": "POST",
        "url": "https://tensor.home.arpa/v1/notifications",
        "authentication": "genericCredentialType",
        "genericAuthType": "httpHeaderAuth",
        "sendBody": True,
        "contentType": "json",
        "specifyBody": "keypair",
        "bodyParameters": {
            "parameters": [
                {"name": "source", "value": "n8n/github"},
                {"name": "title", "value": "GitHub notification"},
                {"name": "body", "value": "={{ $json.message || $json.text || 'GitHub event' }}"},
                {"name": "dedupe_key", "value": "={{ $json.deliveryId || '' }}"},
                {"name": "urgency", "value": "normal"},
                {"name": "expire_ms", "value": 15000},
            ]
        },
        "options": {},
    },
    "id": NODE_ID,
    "name": TARGET_NAME,
    "type": "n8n-nodes-base.httpRequest",
    "typeVersion": 4.2,
    "position": [730, 660],
    # Deliberately disabled until an n8n Header Auth credential is assigned.
    "disabled": True,
    # Failure must not block independently delivered Photon/Telegram alerts.
    "onError": "continueRegularOutput",
}


def load_workflow(path):
    source = json.loads(Path(path).read_text(encoding="utf-8"))
    if isinstance(source, list):
        matches = [w for w in source if w.get("id") == WORKFLOW_ID]
    elif isinstance(source, dict):
        matches = [w for w in source.get("workflows", []) if w.get("id") == WORKFLOW_ID]
        if source.get("id") == WORKFLOW_ID:
            matches.append(source)
    else:
        matches = []
    if len(matches) != 1:
        raise ValueError(f"expected one workflow {WORKFLOW_ID}, found {len(matches)}")
    return copy.deepcopy(matches[0])


def patch(workflow):
    names = {node.get("name") for node in workflow.get("nodes", [])}
    for required in (
        "Manual Trigger", "Prepare Test", "Telegram", "Photon",
        "GitHub Webhook", "Verify GitHub Signature", "Format GitHub Event",
        "Deduplicate GitHub Delivery",
    ):
        if required not in names:
            raise ValueError(f"missing expected node {required}")
    if TARGET_NAME in names:
        raise ValueError("Tensor node already exists; refusing a duplicate")

    conn = workflow.get("connections", {})
    for source in ("Prepare Test", "Deduplicate GitHub Delivery"):
        streams = conn.get(source, {}).get("main", [])
        if not streams or not streams[0]:
            raise ValueError(f"missing normal output from {source}")
        destinations = {edge["node"] for edge in streams[0]}
        if not {"Telegram", "Photon"}.issubset(destinations):
            raise ValueError(f"{source} does not feed both existing destinations")

    workflow["nodes"].append(copy.deepcopy(TENSOR_NODE))
    for source in ("Prepare Test", "Deduplicate GitHub Delivery"):
        conn[source]["main"][0].append({"node": TARGET_NAME, "type": "main", "index": 0})
    return workflow


def public_manifest(workflow):
    """Architecture only: never expose live params, pin data or credentials."""
    return {
        "schema": "tensor-notification-workflow-manifest/v1",
        "note": "SANITIZED GRAPH, NOT AN IMPORTABLE WORKFLOW. Original parameters withheld.",
        "id": workflow["id"],
        "name": workflow.get("name"),
        "nodes": [
            {
                "name": n.get("name"),
                "type": n.get("type"),
                "disabled": bool(n.get("disabled", False)),
            }
            for n in workflow["nodes"]
        ],
        "connections": workflow.get("connections", {}),
        "tensorNodeParameters": TENSOR_NODE["parameters"],
    }


def write_private(path, obj):
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL
    fd = os.open(path, flags, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=2, ensure_ascii=False)
        f.write("\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--input", required=True, help="private n8n export file")
    ap.add_argument("--private-output", required=True, help="private patched workflow; NEVER commit")
    ap.add_argument("--manifest-output", required=True, help="safe public graph without original params")
    args = ap.parse_args()
    wf = patch(load_workflow(args.input))

    if Path(args.private_output).exists() or Path(args.manifest_output).exists():
        raise ValueError("refusing to overwrite existing output")
    write_private(args.private_output, wf)
    try:
        write_private(args.manifest_output, public_manifest(wf))
    except BaseException:
        Path(args.private_output).unlink(missing_ok=True)
        raise
    print("Prepared private workflow (not deployed):", args.private_output)
    print("Prepared public manifest (no original parameters):", args.manifest_output)
    print("Tensor is DISABLED until the Header Auth credential is configured.")
    print("Existing Telegram and Photon paths are preserved.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, json.JSONDecodeError) as err:
        print("error:", err, file=sys.stderr)
        sys.exit(1)
