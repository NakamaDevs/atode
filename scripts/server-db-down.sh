#!/bin/sh
# Stop and remove the local Postgres container of the Atode server. The data
# volume atode-postgres-data stays; remove it with
# `docker volume rm atode-postgres-data` to start from empty databases.
set -eu
name=atode-postgres
if docker inspect "$name" >/dev/null 2>&1; then
  docker rm --force "$name" >/dev/null
  echo "Removed the $name container."
else
  echo "No $name container."
fi
