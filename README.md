# Cursed Wolf hub

One private machine that runs our apps, and one installable page that opens them.

| Address | What | Code |
|---|---|---|
| `https://hub.<tailnet>.ts.net` | the hub page | `page/` |
| `https://wiki.<tailnet>.ts.net` | the wiki | [cursedwolf-wiki](https://github.com/cursed-wolf-forge/cursedwolf-wiki) |
| `https://meal-roulette.<tailnet>.ts.net` | Meal Roulette | [meal-roulette](https://github.com/kirsten-schelling/meal-roulette) |

Everything is reachable only over Tailscale. The Fly.io app has no public address, and a deploy fails if it ever gets one.

## How it works

- `apps.json` has one entry per app. The image, the addresses, the hub page and the checks all come from it.
- An app's repository only tests and publishes its own image. It knows nothing about the hub.
- `deploy.yml` here looks for new images every 15 minutes. When there is one, it puts the newest image of every app into one image,
  tests it and deploys it. A push to `main` here deploys too. To deploy at once, run Deploy from the Actions tab.
- Each app and the hub page is a tailnet device of its own. An app that stops is started again without touching the others.
- `/data` is the volume: `/data/<app>` is each app's own folder, and `/data/tailnet` keeps the Tailscale identities.

## Adding an app

**1. In the app's repository**, add a `Dockerfile` whose image keeps everything the app needs in one folder, `/<name>`. It runs on
Debian 12, so a program that needs a runtime brings it in that folder. Then add this job to the workflow that tests it:

```yaml
publish:
  if: github.event_name == 'push' && github.ref == 'refs/heads/main'
  needs: [test]
  permissions:
    contents: read
    packages: write
  runs-on: ubuntu-latest
  env:
    REPOSITORY: ghcr.io/${{ github.repository }}
  steps:
    - uses: actions/checkout@v4
    - run: |
        docker build --label "org.opencontainers.image.source=https://github.com/$GITHUB_REPOSITORY" --tag "$REPOSITORY:$GITHUB_SHA" --tag "$REPOSITORY:latest" .
        echo "$TOKEN" | docker login ghcr.io --username "$GITHUB_ACTOR" --password-stdin
        docker push --all-tags "$REPOSITORY"
      env:
        TOKEN: ${{ github.token }}
```

Push once, then make the image public in its package settings. An organisation's packages start private, and the hub cannot read those.

**2. Here**, set the app's secrets if it has any, and add its entry to `apps.json`:

```bash
fly secrets set --stage --app meal-roulette CHORES_DATABASE_URL=...
```

| Field | |
|---|---|
| `name` | its device name, its folder in the image, and so `https://<name>.<tailnet>.ts.net` |
| `title`, `about`, `icon` | its tile on the hub page; `icon` is a path on the app |
| `image` | without a tag |
| `run` | the command that starts it, from inside its folder |
| `serve` | the local port it listens on, or `unix:/run/<name>/<file>` for a socket |
| `secrets` | the only secrets it is given |
| `release` | optional: a command to run before each deploy, such as migrations |
| `packages` | optional: Debian packages it needs |

An app must listen on `127.0.0.1` or a socket. Only behind a socket can it trust the identity headers Tailscale sends, because other
devices on the tailnet can reach local ports. If it limits framing, it must allow `https://hub.<tailnet>.ts.net`.

## Secrets

On the Fly app `meal-roulette`, which has kept its first name: `TS_AUTHKEY`, a reusable Tailscale key that is needed only when a
device joins for the first time, and the secrets named in `apps.json`. `WIKI_DEPLOY_KEY` is an SSH key that can write to the wiki's
pages repository and nothing else.

On GitHub, only here: `FLY_API_TOKEN`.

## If a new version does not arrive

Look at the Deploy runs in the Actions tab. GitHub pauses the 15-minute check when nothing has changed in this repository for 60 days,
and emails first. Turn it on again from the same tab.

To go back to an older version of an app, disable the Deploy workflow first, or the next check brings the newest one back.

## If something does not load

Read `fly logs --app meal-roulette`. A device that is tagged in Tailscale has no person behind it, so the wiki answers 401 there.
