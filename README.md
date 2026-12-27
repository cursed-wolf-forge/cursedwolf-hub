# Cursed Wolf hub

One private machine that runs our apps, and one installable page that opens them.

| Address | What | Code |
|---|---|---|
| `https://hub.<tailnet>.ts.net` | the hub page | `page/` here |
| `https://wiki.<tailnet>.ts.net` | the wiki | [cursedwolf-wiki](https://github.com/kirsten-schelling/cursedwolf-wiki) |
| `https://meal-roulette.<tailnet>.ts.net` | Meal Roulette | [meal-roulette](https://github.com/kirsten-schelling/meal-roulette) |

Everything is reachable only over Tailscale. The Fly.io app has no public address, and a deploy fails if it ever gets one.

## How it works

- Each app builds and tests itself, publishes an image, and calls this repo's `Deploy` workflow. It puts the newest image of every
  app into one image, tests that, and deploys it. A push to `main` here does the same.
- `start.sh` joins the tailnet once per address and starts each app. An app that stops is started again without touching the others.
- The wiki listens on a Unix socket that only Tailscale can reach, because it trusts the identity Tailscale sends with each request.
- The volume at `/data` keeps the Tailscale identities (`tailscale`, `tailnet`) and the wiki's clone of its pages (`wiki`).

## Adding an app

1. Have it publish a public image, and call `kirsten-schelling/cursedwolf-hub/.github/workflows/deploy.yml@main` after that.
2. Copy its files in the `Dockerfile`, and add a `join` and a `keep` line to `start.sh`.
3. Add it to the list in `page/page.js`. It must allow `https://hub.<tailnet>.ts.net` to show it in a frame.

## Secrets

On the Fly app `meal-roulette`, which has kept its first name:

- `TS_AUTHKEY`: a reusable Tailscale key. It is needed only when a device joins for the first time.
- `DATABASE_URL` and `MIGRATE_DATABASE_URL`: Meal Roulette's database.
- `WIKI_DEPLOY_KEY`: an SSH key that can write to the wiki's pages repository and nothing else.

On GitHub, here and in each app's repository: `FLY_API_TOKEN`, from `fly tokens create deploy --app meal-roulette`.

## If something does not load

Read `fly logs --app meal-roulette`. A device that is tagged in Tailscale has no person behind it, so the wiki answers 401 there.
