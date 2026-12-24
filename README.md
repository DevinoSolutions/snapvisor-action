# Snapvisor Upload Action

Upload screenshots to [Snapvisor](https://app.snapvisor.io) for visual regression
testing. A thin composite wrapper around [`@snapvisor/cli`](https://www.npmjs.com/package/@snapvisor/cli)
`upload` — generate your screenshots in CI, point this action at the folder, and it
creates a Snapvisor build and returns its URL.

## Usage

```yaml
name: Visual regression
on: pull_request

permissions:
  contents: read

jobs:
  snapvisor:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      # ... your build/test steps that produce ./screenshots ...

      - name: Upload to Snapvisor
        id: snapvisor
        uses: DevinoSolutions/snapvisor-action@v1
        with:
          token: ${{ secrets.ARGOS_TOKEN }}
          directory: ./screenshots

      # Pass outputs to scripts through env:, never by writing ${{ ... }} into run:.
      - name: Print build URL
        env:
          BUILD_URL: ${{ steps.snapvisor.outputs.build-url }}
        run: echo "Build ${BUILD_URL}"
```

## Inputs

| Input              | Required | Default  | Description                                                                   |
| ------------------ | -------- | -------- | ----------------------------------------------------------------------------- |
| `token`            | No       |          | Snapvisor project token. Optional — tokenless / OIDC setups may omit it.      |
| `directory`        | Yes      |          | Directory containing the screenshots to upload.                               |
| `build-name`       | No       |          | Build name, for running multiple Snapvisor builds in a single CI job.         |
| `parallel`         | No       | `false`  | Enable parallel mode (`true`/`false`) — run multiple builds and combine them. |
| `parallel-total`   | No       |          | Total number of parallel nodes being run.                                     |
| `parallel-nonce`   | No       |          | Unique ID shared by all nodes of a parallel build.                            |
| `reference-branch` | No       |          | Branch used as the baseline for screenshot comparison.                        |
| `cli-version`      | No       | `7.3.1`  | Version of `@snapvisor/cli` to run. See [CLI version](#cli-version).          |

## Outputs

| Output      | Description                                       |
| ----------- | ------------------------------------------------- |
| `build-url` | URL of the Snapvisor build created by the upload. |

## CLI version

The action runs an exact, pinned version of `@snapvisor/cli` (the `cli-version`
default), installed from the lockfile in [`cli/`](./cli) into a temporary
directory outside your workspace with install scripts disabled. A `.npmrc` or a
`node_modules/.bin` inside your repository does not affect which CLI runs.

You can set `cli-version` to another exact version, a range or a dist-tag. Values
that are not an exact version (for example `latest`) still work, but the action
prints a warning because the CLI can then change between builds. Git, URL and
file sources are rejected. The directory is passed to the CLI after `--`.

## Environment variables (drop-in compat with Argos)

Snapvisor is a fork of Argos, and the CLI deliberately keeps the `ARGOS_*` env-var
names so existing Argos setups work unchanged. This action passes the `token` input
through as `ARGOS_TOKEN` for the CLI. If you are migrating from an Argos workflow,
your existing `ARGOS_TOKEN` secret and any `ARGOS_*` variables drop straight in.

## License

MIT — see [LICENSE](./LICENSE).
