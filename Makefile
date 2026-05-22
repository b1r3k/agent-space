DOCKER_REPO_USER ?= deploy
DOCKER_REPO_URI ?= registry.cx-lab.com
DOCKER_IMAGE_NAME ?= muxsture/terminal-workspace
LOCAL_IMAGE ?= terminal-workspace
DOCKER_CONTEXT ?= terminal-workspace
DOCKERFILE ?= $(DOCKER_CONTEXT)/Dockerfile
IMAGE_TAG ?= $(shell cat $(DOCKER_CONTEXT)/VERSION)
REGISTRY_IMAGE := $(DOCKER_REPO_URI)/$(DOCKER_IMAGE_NAME)

.PHONY: check-publish-vars docker-login build-docker-image publish-docker-image docker-image

check-publish-vars:
	@test -n "$(DOCKER_REPO_URI)" || { echo "DOCKER_REPO_URI is required for publishing"; exit 1; }
	@test -n "$(DOCKER_IMAGE_NAME)" || { echo "DOCKER_IMAGE_NAME is required for publishing"; exit 1; }
	@test -n "$(DOCKER_REPO_USER)" || { echo "DOCKER_REPO_USER is required for publishing"; exit 1; }
	@test -n "$(IMAGE_TAG)" || { echo "IMAGE_TAG is required for publishing"; exit 1; }

docker-login: check-publish-vars
	@if [ -n "$(DOCKER_REPO_PASSWORD)" ]; then \
		printf '%s\n' "$(DOCKER_REPO_PASSWORD)" | docker login "$(DOCKER_REPO_URI)" --username "$(DOCKER_REPO_USER)" --password-stdin; \
	else \
		docker login "$(DOCKER_REPO_URI)" --username "$(DOCKER_REPO_USER)"; \
	fi

build-docker-image:
	@tags="-t $(LOCAL_IMAGE):$(IMAGE_TAG) -t $(LOCAL_IMAGE):latest"; \
	if [ -n "$(DOCKER_REPO_URI)" ]; then \
		tags="$$tags -t $(REGISTRY_IMAGE):$(IMAGE_TAG) -t $(REGISTRY_IMAGE):latest"; \
	fi; \
	DOCKER_BUILDKIT=1 docker build -f "$(DOCKERFILE)" $$tags "$(DOCKER_CONTEXT)"

publish-docker-image: docker-login
	docker push "$(REGISTRY_IMAGE):$(IMAGE_TAG)"
	docker push "$(REGISTRY_IMAGE):latest"

docker-image: build-docker-image publish-docker-image
