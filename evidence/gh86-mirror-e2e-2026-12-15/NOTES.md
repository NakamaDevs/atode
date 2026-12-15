# GH-86 mirror E2E, 2026-12-15

`mise run e2e:mirror` on the owner's Mac (OrbStack), with synthetic data
only. Image `atode-server:0.14.0-4f63178825ef`, built from commit
`4f631788` with `mise run server:image` (linux/amd64, with emulation).

- One Docker network (`172.29.86.0/24`) stands for the tailnet. The main
  Postgres is `172.29.86.10`, the mirror Postgres `172.29.86.20`.
- The mirror uses `deploy/mirror/compose.yaml` as it is, plus
  `e2e/mirror/mirror-network.yaml` for the network and the fixed address.
- The run made and removed its own account, token, containers, volumes,
  and network. Nothing ran against a deployed server.

| Check | Result |
|---|---|
| main-setup.sh, two runs | 1 `pg_hba.conf` line, 1 slot |
| Standby copy and stream | `pg_stat_wal_receiver` status `streaming` |
| Delay, 20 single saves | median 0.183 s, max 0.203 s |
| Save to the mirror | 503 |
| promote.sh with the main Postgres up | exit 3, nothing promoted |
| promote.sh after the main stopped | promoted |
| Mirror server takeover | 3.7 s after the promotion |
| Links listed from the promoted mirror | 220 of 220 |

The delay is from the save answer to the row on the mirror. Each check is
one `docker exec psql`, so the numbers are an upper bound. Over Tailscale
between two hosts, the network adds its round trip.

Not verified here: Tailscale, Dokploy, DNS, and the GHCR image. Those are
owner steps in `docs/mirror.md`.
