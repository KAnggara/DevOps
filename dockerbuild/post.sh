#!/bin/bash
set -eu

abort() {
	printf "%s\n" "$@"
	exit 1
}

logout_docker() {
	echo "🧹 Logging out from ${REGISTRY}..."
	docker logout "${REGISTRY}" || true
	# Hapus file kredensial untuk mencegah residu unencrypted token (terutama pada self-hosted runner)
	rm -f "${HOME}/.docker/config.json" || true
}

main() {
	logout_docker
}

main || abort "Post Run Execute Error!"
