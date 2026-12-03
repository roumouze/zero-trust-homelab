.PHONY: help deps lint syntax check deploy deploy-strict verify scan molecule clean

VAULT_ARGS ?= --ask-vault-pass
EXTRA_ARGS ?=

help: ## Show available ZeroLab targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

deps: ## Install pinned Ansible collections from requirements.yml
	ansible-galaxy collection install -r requirements.yml --force

lint: ## Run yamllint and ansible-lint (production profile)
	yamllint .
	ansible-lint site.yml

syntax: ## Run Ansible playbook syntax-check
	ansible-playbook site.yml --syntax-check -e @group_vars/vault.yml.example

check: ## Dry-run full playbook in --check --diff mode
	ansible-playbook site.yml --check --diff $(VAULT_ARGS) $(EXTRA_ARGS)

deploy: ## Deploy full ZeroLab stack (bootstrap SSH mode)
	ansible-playbook site.yml $(VAULT_ARGS) $(EXTRA_ARGS)

deploy-strict: ## Switch SSH to strict WireGuard-only mode (requires active wg0)
	ansible-playbook site.yml --tags hardening,verify -e ssh_mode=strict $(VAULT_ARGS) $(EXTRA_ARGS)

verify: ## Run post-deployment zero-trust verification suite
	ansible-playbook site.yml --tags verify $(VAULT_ARGS) $(EXTRA_ARGS)

scan: ## Run external nmap surface verification (usage: make scan TARGET=1.2.3.4)
	@test -n "$(TARGET)" || (echo "Usage: make scan TARGET=<PUBLIC_IP_OR_HOST>" && exit 1)
	./scripts/verify-from-outside.sh "$(TARGET)"

molecule: ## Run Molecule test suite using real VM driver (Vagrant)
	molecule test

clean: ## Remove local Ansible caches and Molecule artifacts
	rm -rf .ansible_cache .molecule .vagrant *.retry
