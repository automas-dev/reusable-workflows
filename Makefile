
lint:
	yamllint -c yamllint.yml .

test:
	./increment_version/test.sh
