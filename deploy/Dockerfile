# The Atode server image (M7, issue #9). scripts/server-image.sh builds the
# server bundle for linux/amd64 first, so this file only copies files: no
# RUN step. The build context is build/server/context/, which
# scripts/server-image.sh fills.
#
# cgr.dev/chainguard/glibc-dynamic (the plain variant, 5 layers), built
# 2026-11-28T21:34:00Z, outside the 7-day supply-chain quarantine.
FROM cgr.dev/chainguard/glibc-dynamic@sha256:92f18a7d6956f570a5ebe603c65a7d44ed936f25bed1e392456fbeb74a5ab53a

WORKDIR /app
# Serverpod reads config/, migrations/, and lib/src/generated/protocol.yaml
# relative to its working directory. config/passwords.yaml is left out on
# purpose: production passwords come from the environment.
#
# Only the binary sets a mode. COPY --chmod also applies to the parent
# directories it creates, and a 0644 config/ cannot be entered by the
# non-root user. The other files keep the modes of the build context, and
# scripts/server-image.sh checks the result.
#
# The server is a `dart build cli` bundle (#63): bin/main, and the native
# libraries in lib/. The executable finds lib/ next to bin/, and it must
# keep the name `main`. lib/ also holds the protocol file.
COPY --chown=0:0 --chmod=0755 bin/main /app/bin/main
COPY --chown=0:0 lib /app/lib
COPY --chown=0:0 config/production.yaml /app/config/production.yaml
COPY --chown=0:0 migrations /app/migrations
# The built web app (M10). The server serves it from ATODE_WEB_DIR, which
# defaults to web/ in the working directory.
COPY --chown=0:0 web /app/web
# The built admin app (#13). The server serves it on the admin port from
# ATODE_ADMIN_DIR, which defaults to admin/ in the working directory.
COPY --chown=0:0 admin /app/admin

USER 65532:65532
EXPOSE 8080 8090
ENTRYPOINT ["/app/bin/main", "--mode", "production", "--apply-migrations"]
