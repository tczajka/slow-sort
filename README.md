# GCC, Clang and Rust string sorting is quadratically slow

How long should it take to sort 100 MB of strings lexicographically on one CPU? You
would expect a few seconds, and usually you would be right. This repository
builds 100 MB text files that each look utterly ordinary, yet make the standard
sorting routines crawl: **hours** for GCC's and Clang's `std::sort`, and
**over an hour** for Rust's `sort_unstable`.

## Summary

On my computer, sorting a specially prepared 100 MB file on a single CPU
(details below):

| Sorter | Time |
| --- | --- |
| GNU `sort` | 21 s |
| libstdc++ `std::sort` | 4 h 1 min |
| libc++ `std::sort` | 8 h 27 min |
| Rust `sort_unstable` | 1 h 10 min |

## Building the sorters

On Linux, run `make` with GNU Make and Docker (BuildKit enabled). Docker
downloads the toolchains on the first build and exports static C++, Rust and
GraalVM binaries plus a Java launcher and runtime to `bin/`. Run them on a Linux host
of the same architecture with glibc. No local compiler or Java installation
is needed.

To build just one sorter, use its Make target:

| Target | Toolchain inside Docker |
| --- | --- |
| `make bin/sort-libstdc++` | GCC 16 with libstdc++ |
| `make bin/sort-libc++` | Clang 23 with libc++ 23 |
| `make bin/sort-rust` | Rust 1.100.1 |
| `make bin/sort-java` | Eclipse Temurin JDK 25 |
| `make bin/sort-java-native` | GraalVM Community Native Image for JDK 25 with musl |

The input generator still uses Python 3 on the host. The timing targets use
GNU time when `/usr/bin/time` is available and otherwise fall back to Bash’s
built-in `time`. Both report elapsed time for the sorter alone.

## The data

The examples below use 100 MB per file. The generator uses `FILE_SIZE` in
`src/generate.py` for all five files. Generate them in `data/` with

```
$ make data
```

`data/random.txt` is the baseline: 25 million lines, each three random
lowercase letters. That is exactly 100 MB, which here, and for every file
below, means 100,000,000 bytes.

```
$ wc -lc data/random.txt
 25000000 100000000 data/random.txt
$ head -n 3 data/random.txt
kav
hjf
oed
```

The Unix `sort` command orders it in about twenty seconds on my computer
(`--parallel=1` keeps it on one CPU; by default it would spread the work across
cores):

```
$ /usr/bin/time -f %E sort --parallel=1 data/random.txt > /dev/null
0:21.14
```

## C++ implementation

Let's sort the same way in C++ with `std::sort`. [`src/sort.cpp`](src/sort.cpp)
reads the lines into a vector, sorts them, and prints them back out.

```cpp
// Reads lines from stdin, sorts them with std::sort, writes them to stdout.
#include <algorithm>
#include <iostream>
#include <string>
#include <vector>

int main() {
    std::ios::sync_with_stdio(false);
    std::vector<std::string> lines;
    std::string line;
    while (std::getline(std::cin, line)) {
        lines.push_back(std::move(line));
    }

    std::sort(lines.begin(), lines.end());

    for (const std::string& s : lines) {
        std::cout << s << '\n';
    }
}
```

## Rust implementation

And the same in Rust with `sort_unstable`, which we can use because sorting
strings does not need a stable sort. [`src/sort.rs`](src/sort.rs) reads the
lines, sorts them, and prints them:

```rust
// Reads lines from stdin, sorts them with sort_unstable (ipnsort), writes them to stdout.
use std::io::{self, BufRead, BufWriter, Write};

fn main() {
    let stdin = io::stdin();
    let mut lines: Vec<String> = stdin.lock().lines().map(Result::unwrap).collect();

    lines.sort_unstable();

    let stdout = io::stdout();
    let mut out = BufWriter::new(stdout.lock());
    for line in &lines {
        out.write_all(line.as_bytes()).unwrap();
        out.write_all(b"\n").unwrap();
    }
}
```

## Java implementation

[`src/Sort.java`](src/Sort.java) reads UTF-8 lines from standard input, sorts
them with `ArrayList.sort(null)` in natural string order, and writes them to
standard output. This matches the other sorters for the ASCII datasets here.

```sh
make bin/sort-java
printf 'zzz\naaa\n' | ./bin/sort-java
make time-java
```

Keep `bin/java-runtime/` next to `bin/sort-java`. Docker builds this runtime
with `jlink`. Each timed run includes JVM startup. If the default heap is too
small for the 25 million lines, try `JAVA_TOOL_OPTIONS=-Xmx4g make time-java`
on a machine with enough memory.

### Native Java with GraalVM

Docker compiles the same `src/Sort.java` ahead of time using GraalVM Native
Image. The standalone Linux executable includes the runtime it needs and
can run without `bin/java-runtime/`. The first build takes longer than
compiling the JVM version.

```sh
make bin/sort-java-native
printf 'zzz\naaa\n' | ./bin/sort-java-native
make time-java time-java-native
```

Both targets start a fresh process for each file and measure startup, input,
sorting and output together. Compilation time is excluded.

### Java 25 stress input

`data/slow-java-25.txt` uses seeded, two-character printable ASCII keys.
At each expected run boundary, the generator rearranges the first three
keys to break ascending or descending order after two elements where possible.
[OpenJDK 25 ComparableTimSort](https://github.com/openjdk/jdk/blob/jdk-25-ga/src/java.base/share/classes/java/util/ComparableTimSort.java)
extends short runs using binary insertion sort. Adjacent runs draw from
the same key range, so their sorted values tend to interleave during merges.

The last line absorbs up to two extra bytes to match `FILE_SIZE`. This gives
roughly one third more lines than `random.txt`. The timing includes reading
and writing these extra lines. This experiment makes no claim of quadratic
behavior or a guaranteed slowdown. To isolate the effect of ordering, compare
against a shuffled copy of the same lines.

```sh
shuf data/slow-java-25.txt > data/java-shuffled.txt
time ./bin/sort-java < data/slow-java-25.txt > /dev/null
time ./bin/sort-java < data/java-shuffled.txt > /dev/null
```

## Sorting the random file

On the random file the C++ and Rust sorters are quick, even faster than GNU `sort` was on one
CPU:

```
$ /usr/bin/time -f %E ./bin/sort-libstdc++ < data/random.txt > /dev/null
0:06.35

$ /usr/bin/time -f %E ./bin/sort-libc++ < data/random.txt > /dev/null
0:06.40

$ /usr/bin/time -f %E ./bin/sort-rust < data/random.txt > /dev/null
0:06.82
```

## GCC / libstdc++

`data/slow-libstdc++-16.txt` is another 100 MB file, with about the same number
of lines:

```
$ wc -lc data/slow-libstdc++-16.txt
 25000026 100000000 data/slow-libstdc++-16.txt
```

GNU `sort` orders it in a few seconds, even faster than the random one:

```
$ /usr/bin/time -f %E sort --parallel=1 data/slow-libstdc++-16.txt > /dev/null
0:03.21
```

But libstdc++'s `std::sort` takes **four hours**:

```
$ /usr/bin/time -f %E ./bin/sort-libstdc++ < data/slow-libstdc++-16.txt > /dev/null
4:00:47
```

## Clang / libc++

`data/slow-libc++-23.txt` is the corresponding 100 MB file for libc++:

```
$ wc -lc data/slow-libc++-23.txt
 25000110 100000000 data/slow-libc++-23.txt
```

Again `sort` shrugs it off:

```
$ /usr/bin/time -f %E sort --parallel=1 data/slow-libc++-23.txt > /dev/null
0:03.35
```

And again `std::sort` grinds, this time for **more than eight hours**:

```
$ /usr/bin/time -f %E ./bin/sort-libc++ < data/slow-libc++-23.txt > /dev/null
8:26:57
```

## Rust / `sort_unstable`

`data/slow-rust-1.100.txt` is the 100 MB file for Rust. It has fewer, more varied
lines, but GNU `sort` still handles it in a few seconds:

```
$ wc -lc data/slow-rust-1.100.txt
 8408785 100000000 data/slow-rust-1.100.txt
$ /usr/bin/time -f %E sort --parallel=1 data/slow-rust-1.100.txt > /dev/null
0:05.94
```

`sort_unstable`, though, takes **well over an hour**:

```
$ /usr/bin/time -f %E ./bin/sort-rust < data/slow-rust-1.100.txt > /dev/null
1:10:20
```

## How to reproduce

```
make data    # generate the input files into data/
make         # build the sorters into bin/
make time    # run all benchmarks
```

`make time` builds the sorters and generates missing or outdated inputs
automatically. The full 100 MB benchmarks can take many hours.

| Target | Inputs |
| --- | --- |
| `make time-libstdc++` | random, slow-libstdc++-16, slow-java-25 |
| `make time-libc++` | random, slow-libc++-23, slow-java-25 |
| `make time-rust` | random, slow-rust-1.100, slow-java-25 |
| `make time-java` | All five files on the JVM |
| `make time-java-native` | All five files with GraalVM Native Image |

`make clean` removes `bin/` and `data/`.

## License

Released under the [`MIT LICENSE`](LICENSE).
