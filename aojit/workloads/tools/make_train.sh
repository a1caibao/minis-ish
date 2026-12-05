# GNU make recording workload: a generated project with pattern rules, functions, includes,
# conditionals, -j, -n, -q, rebuild after touch, recursive make.
f() { echo "FAIL make: $*"; }
W=/tmp/makewl; rm -rf $W; mkdir -p $W/src $W/sub && cd $W || exit 1
for i in $(seq 1 300); do echo "line $i" > src/f$i.in; done
cat > sub/Makefile <<'MK'
all: ; @echo sub-done > sub.out
MK
cat > Makefile <<'MK'
SRC := $(wildcard src/*.in)
OUT := $(patsubst src/%.in,build/%.out,$(SRC))
COUNT := $(words $(SRC))
UPPER = $(shell echo $(1) | tr a-z A-Z)
NAMES := $(foreach s,$(SRC),$(basename $(notdir $(s))))
ifeq ($(MODE),fast)
  FLAGS := -fast
else
  FLAGS := -slow
endif
-include build/deps.mk
.PHONY: all clean sub
all: build/all.txt sub
build/%.out: src/%.in | build
	@sed 's/line/LINE/' $< > $@
build:
	@mkdir -p $@
build/all.txt: $(OUT)
	@cat $^ | sort | uniq > $@
	@echo "$(COUNT) $(call UPPER,done) $(FLAGS) $(firstword $(NAMES)) $(lastword $(NAMES))" >> $@
sub:
	@$(MAKE) -s -C sub
clean:
	@rm -rf build sub/sub.out
MK
make -s -j4 || f build
grep -q '300 DONE -slow' build/all.txt || f output
make -q all; [ $? -ne 2 ] || f "-q"
make -n | head -3 > /dev/null || f "-n"
touch src/f5.in; make -s MODE=fast && grep -q -- -fast build/all.txt || f rebuild
for i in 1 2 3; do make -s clean && make -s -j3 || f "round $i"; done
make -p -q > /dev/null 2>&1
make -s nosuchtarget 2>/dev/null && f "missing target accepted"
cd /; rm -rf $W
echo make-train-ok
