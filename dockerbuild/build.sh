#!/bin/bash
set -euo pipefail

SHORT_SHA=$(echo "${SHA}" | head -c 7)

abort() {
  echo "❌ $*" >&2
  exit 1
}

login() {
  echo "🔐 Login ke registry: ${REGISTRY}"
  # Matikan xtrace sementara agar token tidak terekspos jika runner dalam mode debug
  { set +x; } 2>/dev/null
  echo "${PASSWORD}" | docker login -u "${USERNAME}" --password-stdin "${REGISTRY}" || abort "Gagal login!"
}

docker_build() {
  echo "📦 Building image..."

  cd "${WORK_DIR}" || abort "Workdir tidak ditemukan: ${WORK_DIR}"
  pwd

  IMAGE_NAME=$(echo "${IMAGE_NAME}" | tr '[:upper:]' '[:lower:]')

  DATE=$(TZ=Asia/Jakarta date +"%Y%m%d-%H%M")

  # Validasi Dockerfile
  if [[ ! -f "${DOCKERFILE}" ]]; then
    abort "Dockerfile tidak ditemukan di path: ${DOCKERFILE}"
  fi

  case "${BRANCH}" in
    main|master)
      if [[ "${TAG_STRATEGY:-date}" == "run_number" && -n "${RUN_NUMBER:-}" ]]; then
        TAG1="release-${RUN_NUMBER}"
      else
        TAG1="release-${DATE}"
      fi
      TAG_ARGS=(-t "${REGISTRY}/${IMAGE_NAME}:${TAG1}" -t "${REGISTRY}/${IMAGE_NAME}:latest")
      TAGS_STR="${TAG1}, latest"
      ;;
    feature-*)
      TAG1="sit-${SHORT_SHA}"
      TAG_ARGS=(-t "${REGISTRY}/${IMAGE_NAME}:${TAG1}")
      TAGS_STR="${TAG1}"
      ;;
    *)
      TAG1="dev-${SHORT_SHA}"
      TAG_ARGS=(-t "${REGISTRY}/${IMAGE_NAME}:${TAG1}")
      TAGS_STR="${TAG1}"
      ;;
  esac

  echo "🔖 Tag yang digunakan: ${TAGS_STR}"

  # Aktifkan BuildKit untuk performa lebih baik dan fitur caching modern
  export DOCKER_BUILDKIT=1

  # Inisialisasi build-args default (VCS_REF, BUILD_DATE, inline cache)
  BUILD_ARG_LIST=(
    --build-arg "BUILDKIT_INLINE_CACHE=1"
    --build-arg "VCS_REF=${SHA}"
    --build-arg "BUILD_DATE=$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
  )

  # Parse user custom build_args (mendukung pemisah baris baru)
  if [[ -n "${BUILD_ARGS:-}" ]]; then
    while IFS= read -r line || [[ -n "${line}" ]]; do
      # Trim whitespace
      line="$(echo "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
      if [[ -n "${line}" && ! "${line}" =~ ^# ]]; then
        BUILD_ARG_LIST+=(--build-arg "${line}")
      fi
    done <<< "${BUILD_ARGS}"
  fi

  # Cek ketersediaan buildx
  USE_BUILDX=false
  if docker buildx version >/dev/null 2>&1; then
    USE_BUILDX=true
  fi

  if [[ "${USE_BUILDX}" == "true" ]]; then
    echo "⚡ Menggunakan docker buildx"

    # Pastikan builder instance aktif
    if ! docker buildx inspect default-builder >/dev/null 2>&1; then
      docker buildx create --name default-builder --use >/dev/null 2>&1 || docker buildx use default || true
    else
      docker buildx use default-builder || true
    fi

    BUILDX_PROVENANCE_ARG=()
    if [[ -n "${PROVENANCE:-}" ]]; then
      BUILDX_PROVENANCE_ARG=(--provenance="${PROVENANCE}")
    fi

    docker buildx build \
      "${BUILD_ARG_LIST[@]}" \
      "${BUILDX_PROVENANCE_ARG[@]}" \
      --cache-from "${REGISTRY}/${IMAGE_NAME}:latest" \
      --pull \
      --push \
      -f "${DOCKERFILE}" \
      "${TAG_ARGS[@]}" .
  else
    echo "ℹ️ docker buildx tidak tersedia, menggunakan docker build standar"
    docker build \
      "${BUILD_ARG_LIST[@]}" \
      --cache-from "${REGISTRY}/${IMAGE_NAME}:latest" \
      --pull \
      -f "${DOCKERFILE}" \
      "${TAG_ARGS[@]}" .

    echo "🚀 Push image ke ${REGISTRY}"
    docker push "${REGISTRY}/${IMAGE_NAME}:${TAG1}"
    if [[ "${BRANCH}" == "main" || "${BRANCH}" == "master" ]]; then
      docker push "${REGISTRY}/${IMAGE_NAME}:latest"
    fi
  fi
}

main() {
  login
  docker_build
}

main "$@"
