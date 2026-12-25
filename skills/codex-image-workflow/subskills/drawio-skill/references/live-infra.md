# Infrastructure diagram from an approved snapshot

Use the Draw.io infrastructure importers for a local, authorized topology
snapshot. This workflow reads the supplied file; it does not authorize
queries against a live account, remote Docker host, or cluster.

- Terraform: use a sanitized local resource/dependency snapshot. Raw state
  and plans can carry sensitive values; do not collect, retain, or forward them.
- Docker: prefer the approved image, container, network, and volume labels.
  Do not include environment variables, mounts with private paths, or credentials.
- Kubernetes: use topology metadata scoped to the intended namespace. Exclude
  Secret payloads, ConfigMap values, and service account or credential material.
  If sanitized metadata is unavailable, use the declared-config importer instead.

Use the appropriate local importer (`scripts/tfstate.py`,
`scripts/dockerimports.py`, or `scripts/k8simports.py`) on the approved snapshot,
then `scripts/autolayout.py` to render editable Draw.io source. Where redaction
removes dependency edges, describe the result as a partial inventory, not a
complete topology. Label the snapshot date; validate the diagram before export.
