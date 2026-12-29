# Cursed Wolf hub

One private machine that runs our apps, and one installable page that opens them.

| Address | What | Code |
|---|---|---|
| `https://hub.<tailnet>.ts.net` | the hub page | `page/` |
| `https://wiki.<tailnet>.ts.net` | the wiki | [cursedwolf-wiki](https://github.com/cursed-wolf-forge/cursedwolf-wiki) |
| `https://meal-roulette.<tailnet>.ts.net` | Meal Roulette | [meal-roulette](https://github.com/kirsten-schelling/meal-roulette) |

Everything is reachable only over Tailscale. The Fly.io app has no public address, and a deploy fails if it ever gets one.

## How it works

- `apps.json` has one entry per app. The addresses, the hub page and the checks all come from it.
- A push to an app's `main` tests it, sends its folder to the machine and restarts that app. Nothing else restarts.
  `install.sh` does the machine's part: it runs the app's `release` command, switches to the new version, and goes back to the one
  before if the new one does not answer within a minute. The app's workflow fails when that happens.
- A push to `main` here replaces the machine's own image, which restarts every app for a few seconds.
- Each app and the hub page is a tailnet device of its own. An app that stops is started again without touching the others.
- `/data` is the volume: `/data/<app>` is each app's own data, `/data/apps/<app>` its current and previous version, and
  `/data/tailnet` the Tailscale identities. If the volume is ever lost, run each app's workflow again.

## Adding an app

**1. Here**, set the app's secrets if it has any, and add its entry to `apps.json`:

```bash
fly secrets set --stage --app meal-roulette CHORES_DATABASE_URL=...
```

| Field | |
|---|---|
| `name` | its device name, its folder `/<name>` on the machine, and so `https://<name>.<tailnet>.ts.net` |
| `title`, `about`, `icon` | its tile on the hub page; `icon` is a path on the app |
| `run` | the command that starts it, from inside its folder |
| `serve` | the local port it listens on, or `unix:/run/<name>/<file>` for a socket |
| `secrets` | the only secrets it is given |
| `release` | optional: a command to run before switching to a new version, such as migrations |
| `packages` | optional: Debian packages it needs |

An app must listen on `127.0.0.1` or a socket. Only behind a socket can it trust the identity headers Tailscale sends, because other
devices on the tailnet can reach local ports. If it limits framing, it must allow `https://hub.<tailnet>.ts.net`.

Push this first. The app's address has nothing behind it until the next step.

**2. In the app's repository**, add the secret `FLY_API_TOKEN` (`fly tokens create deploy --app meal-roulette --name <name>`), and a
`Dockerfile` whose image keeps everything the app needs in one folder, `/<name>`. It runs on Debian 12, so a program that needs a
runtime brings it in that folder. Then add this job to the workflow that tests it:

```yaml
deploy:
  if: github.event_name == 'push' && github.ref == 'refs/heads/main'
  needs: [test]
  runs-on: ubuntu-latest
  concurrency: deploy
  steps:
    - uses: actions/checkout@v4
    - run: docker build --tag app .
    - run: |
        curl -fsSL https://github.com/superfly/flyctl/releases/download/v0.5.10/flyctl_0.5.10_Linux_x86_64.tar.gz | sudo tar -xz -C /usr/local/bin flyctl
        docker cp "$(docker create app):/<name>/." - > app.tar
        gzip app.tar
        flyctl ssh console --app meal-roulette --command "/hub/install.sh <name>" < app.tar.gz
      env:
        FLY_API_TOKEN: ${{ secrets.FLY_API_TOKEN }}
```

## Secrets

On the Fly app `meal-roulette`, which has kept its first name: `TS_AUTHKEY`, a reusable Tailscale key that is needed only when a
device joins for the first time, and the secrets named in `apps.json`. `WIKI_DEPLOY_KEY` is an SSH key that can write to the wiki's
pages repository and nothing else.

On GitHub, here and in each app's repository: `FLY_API_TOKEN`. Each repository has a token of its own, but every one of them can
change the whole machine.

## If a new version does not arrive

Look at the app's latest run in its Actions tab. To go back to an older version, revert the commit and push.

## If something does not load

Read `fly logs --app meal-roulette`. A device that is tagged in Tailscale has no person behind it, so the wiki answers 401 there.
