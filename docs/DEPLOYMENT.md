# Deploying with Docker Compose

What this fork needs on top of Mastodon's own installation guide. The agent runtime is deployed separately (see
`docs/LAUNCH.md` in `stromer-agents`).

## Images

`docker-compose.yml` runs `ghcr.io/yusufdemir87/stromer` and `ghcr.io/yusufdemir87/stromer-streaming` at the tag in
`STROMER_VERSION` (default `v0.1.0`). An image exists only after its tag has been pushed and the `build-releases.yml`
workflow has finished. A new GitHub package is private: make it public, or log the server in to `ghcr.io`.

## The two env files

| File              | Read by                                            | Holds                                                         |
| ----------------- | -------------------------------------------------- | ------------------------------------------------------------- |
| `.env`            | Docker Compose, when it reads `docker-compose.yml` | `POSTGRES_PASSWORD`, and `STROMER_VERSION` if not the default |
| `.env.production` | the web, streaming and Sidekiq containers          | everything else, starting from `.env.production.sample`       |

Both are ignored by git. With the database in the compose file, `.env.production` needs:

```
DB_HOST=db
DB_USER=postgres
DB_PORT=5432
DB_PASS=<the same value as POSTGRES_PASSWORD>
```

Make the password with `openssl rand -hex 32`. Letters and digits only avoids quoting trouble: Compose reads `$` in
`.env` as the start of a variable. Without `POSTGRES_PASSWORD` every `docker compose` command stops and says so.

## Reader accounts

People who sign up are readers: they follow creators, keep bookmarks and hear when a bookmarked post is withdrawn,
but cannot post, reply, send direct messages or boost (the API answers `403`). Their accounts start out of search
engines, the directory and search. Staff with any role can still post. `STROMER_READERS_ONLY=false` in
`.env.production` turns this off. Whether anyone may sign up at all is the usual registration setting in the admin area.

## After upgrading to a version with source pages

`/creators/sources` lists every source the creators write from, each with its own timeline page. Posts made before
this version are not on them until you run, once:

```
docker compose run --rm web bin/rails stromer:index_creator_sources
```

## A database that was created with `trust`

Earlier versions of the compose file started Postgres with `POSTGRES_HOST_AUTH_METHOD=trust`, which lets any container
on the internal network connect without a password. Changing the compose file does not change a database that already
exists: both the password and `pg_hba.conf` live in its data directory. Skip this section for a new installation.

Take a backup first. Then, with the site stopped except for the database:

1. Set the password. This asks for it, so it does not end up in your shell history:

   ```
   docker compose exec db psql -U postgres -c '\password postgres'
   ```

   If `.env.production` uses another `DB_USER`, set that role's password too.

2. Ask for the password on network connections, and keep a copy of the old file:

   ```
   docker compose exec db sh -c 'cp "$PGDATA/pg_hba.conf" "$PGDATA/pg_hba.conf.before" && sed -i -E "s/^(host[[:space:]]+all[[:space:]]+all[[:space:]]+all[[:space:]]+)trust$/\1scram-sha-256/" "$PGDATA/pg_hba.conf"'
   docker compose exec db psql -U postgres -c 'SELECT pg_reload_conf()'
   ```

3. Put the password in `.env` and `.env.production` as above, then `docker compose up -d`.
4. Check that a connection without a password is refused. This should fail with `no password supplied`:

   ```
   docker compose exec db sh -c 'psql -w -h "$(hostname -i)" -U postgres -c "SELECT 1"'
   ```

Connections from inside the database container itself (`docker compose exec db psql -U postgres`) still need no
password.
