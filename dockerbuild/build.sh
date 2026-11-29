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

  # Strategi Caching:
  # 1. --cache-from: Mengambil layer cache dari image 'latest' di registry untuk mempercepat build.
  # 2. --build-arg BUILDKIT_INLINE_CACHE=1: Menyimpan metadata cache di dalam image yang di-push agar bisa digunakan build berikutnya.
  # 3. --pull: Memastikan base image selalu up-to-date.
  docker build \
    --build-arg BUILDKIT_INLINE_CACHE=1 \
    --cache-from "${REGISTRY}/${IMAGE_NAME}:latest" \
    --pull \
    -f "${DOCKERFILE}" \
    "${TAG_ARGS[@]}" .

  echo "🚀 Push image ke ${REGISTRY}"
  docker push "${REGISTRY}/${IMAGE_NAME}:${TAG1}"
  if [[ "${BRANCH}" == "main" || "${BRANCH}" == "master" ]]; then
    docker push "${REGISTRY}/${IMAGE_NAME}:latest"
  fi
}

main() {
  login
  docker_build
}

main "$@"
