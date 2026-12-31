SHELL := /bin/bash

PYTHON        = python3
# Report elapsed time only, even without GNU time.
ifneq ($(wildcard /usr/bin/time),)
TIME          = /usr/bin/time -f %E
else
TIME          = TIMEFORMAT='%3lR'; time
endif

SORTERS = bin/sort-libstdc++ bin/sort-libc++ bin/sort-rust bin/sort-java bin/sort-java-native
DATA = data/random.txt data/slow-libstdc++-16.txt data/slow-libc++-23.txt data/slow-rust-1.100.txt data/slow-java-25.txt

BENCHMARKS = time-libstdc++ time-libc++ time-rust time-java time-java-native
.PHONY: all clean data time $(BENCHMARKS)
all: $(SORTERS)

bin/sort-libstdc++ bin/sort-libc++: src/sort.cpp
bin/sort-rust: src/sort.rs
bin/sort-java bin/sort-java-native: src/Sort.java

# Docker stage names use xx in place of ++.
$(SORTERS): Dockerfile .dockerignore Makefile
	docker build --target $(subst ++,xx,$(@F)) --output type=local,dest=bin .
	@touch -c "$@"

# Generate all sort inputs into data/ (one run produces all five files).
$(DATA) &: src/generate.py
	$(PYTHON) src/generate.py

data: $(DATA)

time: $(BENCHMARKS)

time-libstdc++: bin/sort-libstdc++ data/random.txt data/slow-libstdc++-16.txt data/slow-java-25.txt
time-libc++: bin/sort-libc++ data/random.txt data/slow-libc++-23.txt data/slow-java-25.txt
time-rust: bin/sort-rust data/random.txt data/slow-rust-1.100.txt data/slow-java-25.txt
time-java: bin/sort-java $(DATA)
time-java-native: bin/sort-java-native $(DATA)

# Each benchmark lists its executable first, followed by its inputs.
$(BENCHMARKS):
	@for input in $(filter data/%,$^); do \
		echo "$(patsubst time-%,%,$@) on $$input:"; \
		$(TIME) ./$< < "$$input" > /dev/null || exit 1; \
	done

clean:
	rm -rf bin data
