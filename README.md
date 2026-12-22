# Reusable GitHub Workflows

These workflows and actions contain common tasks in github actions workflows.

**V0 ⟶ V1 Migration**

- `setup_python` action was removed
- `create_tag` action was replaced with `increment_version` action using `tag` input
- `increment_version` input `create_tag` was replaced with `dry-run`

## Actions

### Increment Version

Uses: `automas-dev/reusable-workflows/increment_version`

Selects the next semantic version from a `Release` footer or conventional commit
prefix in the commit message, then creates a git tag for it. See
[increment_version/README.md](increment_version/README.md) for details.

**Inputs**

| Name                   | Required | Default | Description                                                                              |
| ---------------------- | -------- | ------- | ---------------------------------------------------------------------------------------- |
| `dry-run`              | false    | false   | Skip tag creation and only output new version                                            |
| `tag`                  | false    |         | Explicit tag to use instead of generating one, must not be older than the latest version |
| `aliases`              | false    | false   | Create / update alias tags for major and minor versions                                  |
| `prefix`               | false    |         | Prefix used when creating tags                                                           |
| `conventional-commits` | false    | true    | Use conventional commit prefixes when there is no `Release` footer                       |
| `default-patch`        | false    | true    | Increment the patch version when nothing else selects a version                          |

**Outputs**

| Name              | Description                 |
| ----------------- | --------------------------- |
| `current-version` | The previous version        |
| `version`         | The new version             |
| `tag`             | Git tag for the new version |

Example splitting version increment and tag creation

```yaml
steps:
  - uses: automas-dev/reusable-workflows/increment_version@v1.1
    id: version
    with:
      dry-run: true

  - run: echo Do stuff with ${{ steps.version.outputs.version }} or ${{ steps.version.outputs.tag }}

  - uses: automas-dev/reusable-workflows/increment_version@v1.1
    with:
      tag: ${{ steps.version.outputs.tag }}
```

## Workflows

### Increment Version

Uses: `automas-dev/reusable-workflows/.github/workflows/increment_version.yml`

This is a convenience wrapper of the `Increment Version` action.

**Inputs**

| Name                   | Required | Default | Description                                                                              |
| ---------------------- | -------- | ------- | ---------------------------------------------------------------------------------------- |
| `dry-run`              | false    | false   | Skip tag creation and only output new version                                            |
| `tag`                  | false    |         | Explicit tag to use instead of generating one, must not be older than the latest version |
| `aliases`              | false    | false   | Create / update alias tags for major and minor versions                                  |
| `prefix`               | false    |         | Prefix used when creating tags                                                           |
| `conventional-commits` | false    | true    | Use conventional commit prefixes when there is no `Release` footer                       |
| `default-patch`        | false    | true    | Increment the patch version when nothing else selects a version                          |

**Outputs**

| Name              | Description                 |
| ----------------- | --------------------------- |
| `current-version` | The previous version        |
| `version`         | The new version             |
| `tag`             | Git tag for the new version |

### Terraform Deploy

Uses: `automas-dev/reusable-workflows/.github/workflows/terraform_deploy.yml`

This workflow needs to inherit secrets.

```yaml
jobs:
  tf:
    uses: automas-dev/reusable-workflows/.github/workflows/terraform_deploy.yml@v1.1
    secrets: inherit
```

Deploy terraform code. Optionally includes increment version. This requires
the pull-request write permission.

```yaml
jobs:
  tf:
    uses: automas-dev/reusable-workflows/.github/workflows/terraform_deploy.yml@v1.1
    permissions:
      contents: write
      pull-requests: write
```

**Inputs**

| Name                | Required | Default   | Description                                               |
| ------------------- | -------- | --------- | --------------------------------------------------------- |
| `git-tag`           | false    |           | Git version tag type                                      |
| `increment-version` | false    | true      | Increment version tag instead of using git-tag input type |
| `working-directory` | false    | terraform | Location of terraform code type                           |
| `version-aliases`   | false    | false     | Create / update alias tags for major and minor versions   |

**Repo Variables**

These vars need to be available in the github repo.

| Name                 | Description                         |
| -------------------- | ----------------------------------- |
| `TFSTATE_BUCKET`     | R2 bucket name                      |
| `TFSTATE_ACCOUNT_ID` | Cloudflare account id for R2 bucket |

**Repo Secrets**

These secrets need to be available in the github repo.

| Name                 | Description                            |
| -------------------- | -------------------------------------- |
| `TFSTATE_ACCESS_KEY` | R2 bucket access key for tf state file |
| `TFSTATE_SECRET_KEY` | R2 bucket secret key for tf state file |

**Outputs**

These are the same outputs from increment_version. They will be populated
regardless of the `increment-version` input and will not be altered by the
`git-tag` input.

| Name              | Description          |
| ----------------- | -------------------- |
| `current-version` | The previous git tag |
| `version`         | The new version      |

## Check Job

The `check` job uses [re-actors/alls-green](https://github.com/re-actors/alls-green)
to evaluate the results of its dependencies.

```yaml
jobs:
  lint:
    ...

  test:
    ...

  check:
    runs-on: ubuntu-latest
    if: always()

    needs: [lint, test]

    steps:
      - uses: re-actors/alls-green@release/v1
        with:
          jobs: ${{ toJSON(needs) }}
```

## How to use actions and workflows

Reusable actions and workflows are included using the github user / repo names
followed by a path to a file in the repo. Actions use a path to the folder
containing `action.yml` while workflows use a path to the workflow yaml file.

### Action

In this example, the file `increment_version/action.yml` is being used from the
`automas-dev/reusable-workflows` repo using branch `main`. Tags can also be
instead of a branch name.

`.github/workflows/ci.yml`

```yaml
on:
  push:

jobs:
  increment_version:
    runs-on: ubuntu-latest

    permissions:
      contents: write

    steps:
      - uses: actions/checkout@v6

      - uses: automas-dev/reusable-workflows/increment_version@v1.1
```

### Workflow

In this example, the file `.github/workflows/increment_version.yml` is being
used from the `automas-dev/reusable-workflows` repo using branch `main`. Tags
can also be instead of a branch name.

`.github/workflows/ci.yml`

```yaml
on:
  push:

jobs:
  increment_version:
    uses: automas-dev/reusable-workflows/.github/workflows/increment_version.yml@v1.1
    secrets: inherit

    permissions:
      contents: write
```
