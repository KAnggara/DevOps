# Delete Image From Registry

GitHub Action for pruning old container image versions from GitHub Container Registry (GHCR).

## Action Steps

1. Login to GHCR with `GH_TOKEN`.
2. Validate `ORG_NAME` and `REPO_NAME`.
3. Retain the latest `keep_release` release images (default: `5`) and `keep_non_release` non-release images (default: `2`).
4. Delete older image versions via the GitHub REST API.
5. Clean up registry login credentials in `post.sh` (`if: always()`).

## Usage

```yaml
- uses: KAnggara/DevOps/ghcr/delete@main
  with:
    github_token: ${{ secrets.GITHUB_TOKEN }}
    keep_release: "5"
    keep_non_release: "2"
```

## Inputs
- `github_token`: GitHub token with registry access (required).
- `keep_release`: Number of release images to keep (default: `5`).
- `keep_non_release`: Number of non-release images to keep (default: `2`).
