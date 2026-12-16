.PHONY: all install-tools validate fmt docs test test-parallel test-sequential test-local validor

all: install-tools validate fmt docs

install-tools:
	go install github.com/terraform-docs/terraform-docs@latest

TEST_ARGS := $(if $(skip-destroy),-skip-destroy=$(skip-destroy)) \
             $(if $(exception),-exception=$(exception)) \
             $(if $(example),-example=$(example)) \
             $(if $(local),-local=$(local))

# Tests run with validor's runner, built from the validor module itself, so this
# repository has no Go code and no validor version to maintain. CI sets VALIDOR_VERSION
# once (validate.yml in terraform-azure-workflows); local runs use validor's latest
# release, or pin one with: make test VALIDOR_VERSION=vX.Y.Z
# Pass any other runner flag with ARGS, e.g.: make test ARGS="-namespace foo"
VALIDOR_MODULE = github.com/cloudnationhq/az-cn-go-validor
VALIDOR = $(shell go env GOPATH)/bin/validor.test

validor:
	@v="$(VALIDOR_VERSION)"; \
	[ -n "$$v" ] || v=$$(go list -m -f '{{.Version}}' $(VALIDOR_MODULE)@latest) || exit 1; \
	echo "validor $$v"; \
	go mod download $(VALIDOR_MODULE)@$$v && \
	mkdir -p "$(dir $(VALIDOR))" && \
	go test -C "$$(go env GOMODCACHE)/$(VALIDOR_MODULE)@$$v/runner" -tags validor_runner -c -o "$(VALIDOR)" .

test: validor
	"$(VALIDOR)" -mode single -test.timeout 60m $(TEST_ARGS) $(ARGS)

test-sequential: validor
	"$(VALIDOR)" -mode sequential -test.timeout 60m $(TEST_ARGS) $(ARGS)

test-parallel: validor
	"$(VALIDOR)" -mode parallel -test.timeout 60m $(TEST_ARGS) $(ARGS)

test-local: validor
	"$(VALIDOR)" -mode local -test.timeout 60m $(TEST_ARGS) $(ARGS)

docs:
	@echo "Generating documentation for root and modules..."
	terraform-docs markdown document . --output-file README.md --output-mode inject --hide modules
	for dir in modules/*; do \
		if [ -d "$$dir" ]; then \
			echo "Processing $$dir..."; \
			(cd "$$dir" && terraform-docs markdown document . --output-file README.md --output-mode inject --hide modules) || echo "Skipped: $$dir"; \
		fi \
	done

fmt:
	terraform fmt -recursive

validate:
	terraform init -backend=false
	terraform validate
	@echo "Cleaning up initialization files..."
	rm -rf .terraform terraform.tfstate terraform.tfstate.backup .terraform.lock.hcl
