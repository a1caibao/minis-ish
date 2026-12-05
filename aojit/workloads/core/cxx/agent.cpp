// C++ workload for libstdc++ / libgcc_s: strings, streams, containers, algorithms, regex,
// exceptions (unwinding through libgcc_s), threads, chrono, filesystem, locale.
#include <algorithm>
#include <atomic>
#include <cstdlib>
#include <chrono>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <map>
#include <memory>
#include <mutex>
#include <numeric>
#include <random>
#include <regex>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <unordered_map>
#include <variant>
#include <vector>

struct ParseError : std::runtime_error { using std::runtime_error::runtime_error; };

static int parse_field(const std::string &s, int depth) {
    if (depth > 0) {
        try { return parse_field(s, depth - 1); }
        catch (const ParseError &) { throw; }
    }
    if (s.empty() || !isdigit((unsigned char) s[0])) throw ParseError("bad field: " + s);
    return std::stoi(s);
}

int main(int argc, char **argv) {
    int rounds = argc > 1 ? std::atoi(argv[1]) : 3;
    std::mt19937 rng(42);
    long checksum = 0;
    for (int r = 0; r < rounds; r++) {
        // strings and streams
        std::ostringstream os;
        for (int i = 0; i < 20000; i++) os << "line " << i << " value=" << std::fixed << std::setprecision(3) << i / 7.0 << '\n';
        std::istringstream is(os.str());
        std::string line; std::vector<std::string> lines;
        while (std::getline(is, line)) lines.push_back(line);
        // containers and algorithms
        std::unordered_map<std::string, int> freq; std::map<int, std::string> ordered; std::set<std::string> uniq;
        for (auto &l : lines) { freq[l.substr(0, 6)]++; ordered[(int) l.size()] = l; uniq.insert(l.substr(l.size() - 3)); }
        std::vector<int> v(100000); std::iota(v.begin(), v.end(), 0); std::shuffle(v.begin(), v.end(), rng);
        std::sort(v.begin(), v.end()); std::stable_sort(v.begin(), v.end(), std::greater<int>());
        checksum += std::accumulate(v.begin(), v.begin() + 100, 0L) + freq.size() + ordered.size() + uniq.size();
        // regex
        std::regex re(R"(line (\d+) value=(\d+)\.(\d{3}))");
        std::smatch m; int hits = 0;
        for (size_t i = 0; i < lines.size(); i += 7) if (std::regex_match(lines[i], m, re)) hits += std::stoi(m[1]) & 1;
        std::string rep = std::regex_replace(os.str().substr(0, 20000), std::regex("value="), "v:");
        checksum += hits + (long) rep.size();
        // exceptions through several frames
        int caught = 0;
        for (int i = 0; i < 3000; i++) {
            try { checksum += parse_field(i % 3 ? std::to_string(i) : "x" + std::to_string(i), 8); }
            catch (const ParseError &e) { caught++; }
            catch (const std::exception &e) { std::cerr << "unexpected " << e.what() << "\n"; return 2; }
        }
        try { (void) std::vector<int>().at(5); } catch (const std::out_of_range &) { caught++; }
        try { throw std::variant<int, std::string>("s"); } catch (std::variant<int, std::string> &) { caught++; }
        if (caught != 1002) { std::cerr << "caught " << caught << "\n"; return 3; }
        // threads, mutex, atomics, shared_ptr
        std::atomic<long> total{0}; std::mutex mu; std::vector<std::thread> ts; std::vector<std::shared_ptr<std::string>> shared;
        for (int t = 0; t < 4; t++) ts.emplace_back([&, t] {
            long local = 0;
            for (int i = 0; i < 20000; i++) local += (i * t) % 13;
            std::lock_guard<std::mutex> g(mu); shared.push_back(std::make_shared<std::string>(std::to_string(local)));
            total += local;
        });
        for (auto &t : ts) t.join();
        checksum += total + (long) shared.size();
        // filesystem and fstream
        namespace fs = std::filesystem;
        fs::path dir = fs::temp_directory_path() / ("cxxwl" + std::to_string(r));
        fs::create_directories(dir / "sub");
        for (int i = 0; i < 50; i++) { std::ofstream(dir / "sub" / ("f" + std::to_string(i) + ".txt")) << lines[i] << "\n"; }
        size_t n = 0; for (auto &e : fs::recursive_directory_iterator(dir)) n += e.is_regular_file();
        std::error_code ec; fs::remove_all(dir, ec);   // ish: remove_all can fail with EPERM, fall back to rm
        if (ec) std::system(("rm -rf " + dir.string()).c_str());
        checksum += (long) n;
    }
    auto now = std::chrono::system_clock::now().time_since_epoch().count();
    std::cout << "cxx checksum " << checksum << " t " << (now > 0) << std::endl;
    return 0;
}
