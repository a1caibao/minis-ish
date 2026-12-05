# Build the C++ and GMP workload programs once (g++ / gcc in the guest).
set -e
cd /tmp/aojit/core/cxx
g++ -O2 -std=c++17 -pthread -o agent agent.cpp
gcc -O2 -o gmpwl gmp.c -lgmp
./agent 1 | grep -q 'cxx checksum' && ./gmpwl | grep -q 'gmp digits=' && echo cxx-setup-ok
