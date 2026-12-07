# dsv/benchmark/README.md

Scripts measuring how fast DSV reads and writes, and what it allocates, against stdlib CSV. Measurements, not tests: the tests check results only. Not listed in the gemspec, so they do not ship with the gem.

## The scripts

The samples, in `samples.rb`, are 100,000 rows of ten fields each: `quoted`, every field wrapped in double quotes; `mixed`, every other field quoted and holding a comma; and `plain`, no quotes at all.

`read_and_write.rb` times reading each sample and writing, as the best of 10 runs, with the objects made a row. DSV reads each into Hashes, as it does by default, and into Arrays, under `as_array:`; stdlib CSV reads into Arrays. Given a directory, it reads each file in it too, and writes those rows back instead of the mixed sample's. Run it once for DSV and once for stdlib CSV, so that each is timed in a process of its own:

    ruby benchmark/read_and_write.rb lib
    ruby benchmark/read_and_write.rb csv

To compare a released version, unpack its lib into a directory of its own and point the script there:

    git archive v0.16.2 lib | tar -x -C /some/directory
    ruby benchmark/read_and_write.rb /some/directory/lib

`allocations.rb` lists each line in a lib directory which makes objects while 1,000 rows of a sample are read into Hashes, or into Arrays under `--as-array`, with how many it makes a row. The sample and quote mode are optional:

    ruby benchmark/allocations.rb lib
    ruby benchmark/allocations.rb lib plain none
    ruby benchmark/allocations.rb --as-array lib plain none

`layers.rb` reads the plain sample one layer of DSV's work under `:none` at a time, without DSV itself: split alone; through a lambda, as the reader chosen for a mode is called; into a Hash keyed by position, as `parse_fields()` builds and DSV gives by default; and back to an Array, as `as_array:` gives.

`history.rb` times reading with a library's defaults, no header and no quote mode, as the best of 10 runs, with the objects made a row. It takes stdlib CSV, an earlier stdlib CSV's `csv.rb`, FasterCSV's `faster_csv.rb`, or the `dsv.rb` or `SimpleCSV.rb` of any version of this library, and reads the test data of 0.9.9's own speed test besides the samples and any directory of files:

    ruby benchmark/history.rb csv
    git archive v0.12.9 lib | tar -x -C /some/directory
    ruby benchmark/history.rb /some/directory/lib/dsv.rb
    git archive 2f07308 SimpleCSV.rbd | tar -x -C /some/directory
    git show a7d624e:SimpleCSV.rbd/lib/NilClass/default_to.rb > /some/directory/SimpleCSV.rbd/lib/NilClass/default_to.rb
    ruby benchmark/history.rb /some/directory/SimpleCSV.rbd/SimpleCSV.rb

0.9.9 requires `NilClass/default_to.rb` but does not hold it, it having been removed in 0.9.2 and put back in 0.9.10; 0.9.10's is the one taken.

`history18.rb` is `history.rb` for Ruby 1.8, on which FasterCSV runs unchanged and stdlib CSV is Ruby 1.8's own. It takes `csv`, `faster_csv.rb` or a `SimpleCSV.rb`, and gives the time alone, Ruby 1.8 counting no objects allocated. `samples.rb` is written so as Ruby 1.8 loads it too.

    ruby benchmark/history18.rb csv
    ruby benchmark/history18.rb /some/directory/fastercsv-1.5.4/lib/faster_csv.rb
    ruby benchmark/history18.rb /some/directory/SimpleCSV.rbd/SimpleCSV.rb

## Findings at 0.16.4, 0.16.5 and 0.17.0

On Ruby 4.0.7 with stdlib CSV 3.3.7, arm64. The files are a day of NEMWEB's dispatch files, 288 of them, 340,069 rows. Seconds, best of 10, then objects made a row. Runs differ by up to a tenth.

Reading into Hashes, DSV's default, against stdlib CSV reading into Arrays:

| Reading | 0.16.4 | 0.16.5 | 0.17.0 | stdlib CSV |
|---|---|---|---|---|
| the files, default | 2.02, 36.7 | 2.04, 36.7 | 2.08, 36.7 | 1.30, 24.3 |
| quoted, default | 0.72, 48 | 0.73, 48 | 0.72, 48 | 0.39, 24 |
| quoted, `:double` | 0.34, 20 | 0.31, 20 | 0.32, 20 | 0.39, 24 |
| mixed, default | 0.65, 38 | 0.68, 38 | 0.68, 38 | 0.69, 36 |
| plain, default | 0.32, 17 | 0.33, 17 | 0.31, 17 | 0.23, 14 |
| plain, `:none` | 0.20, 15 | 0.19, 15 | 0.20, 15 | 0.23, 14 |
| **Writing** the files | 1.58, 57 | 1.59, 57 | 1.60, 57 | 1.15, 3 |

Reading into Arrays, under `as_array:`:

| Reading | 0.16.4 | 0.16.5 | 0.17.0 |
|---|---|---|---|
| the files, default | 2.46, 40.7 | 2.45, 40.7 | 2.49, 40.7 |
| quoted, default | 0.88, 52 | 0.87, 52 | 0.84, 52 |
| quoted, `:double` | 0.49, 24 | 0.42, 24 | 0.46, 24 |
| mixed, default | 0.84, 42 | 0.85, 42 | 0.81, 42 |
| plain, default | 0.45, 21 | 0.46, 21 | 0.46, 21 |
| plain, `:none` | 0.29, 19 | 0.30, 19 | 0.30, 19 |

Stdlib CSV has no modes; its default reads each sample as it reads them all, so its figures stand against `:double` and `:none` too, and are given there. Under a mode declared, DSV's Hashes are read faster than stdlib CSV's Arrays: 0.32 s against 0.39 s for the quoted sample, and 0.20 s against 0.23 s for the plain one. It is in the default mode, which looks for quotes in every row, that DSV is slower, except on the mixed sample, where the two are level. Every `as_array:` figure is slower than its Hash one, since the Array is made from the Hash.

0.16.5, which takes a column's name as a Symbol or a String, and 0.17.0, which chooses a mode's reader once when the mode is set, each measure as 0.16.4 does.

### Frozen literals, 0.16.3

Without `frozen_string_literal: true`, each String literal is a new String every time it is reached: `'"'` and `'""'` in the quoted reader were made several times for each quoted field. Reading the files into Arrays under 0.16.2 and then 0.16.3:

| | 0.16.2 | 0.16.3 |
|---|---|---|
| objects | 29.5 million | 13.8 million |
| minor collections | 598 | 342 |
| major collections | 91 | 11 |
| time collecting | 627 ms | 331 ms |

Fewer objects means fewer collections, and fewer objects surviving one collection to be promoted, so far fewer major ones. Writing was unchanged, at 57 objects a row either way.

### Where the objects go, 0.16.3

Reading the quoted sample into Hashes in the default mode makes 48 objects a row. 46 of them are traced to a line:

| a row | made by |
|---|---|
| 30 | `piece.delete_prefix('"').delete_suffix('"').gsub('""', '"')` in `split_quoted()`: three Strings a field |
| 11 | `row.split(separator, -1)`: the Array and ten pieces |
| 2 | the line read, and the Array made by splatting `selected_columns` to `parse_fields()` |
| 1 | `raw_row.chomp(@row_separator)` |
| 1 | the `fields` Array built in `split_quoted()` |
| 1 | the Hash `parse_fields()` builds, which is the row |

The other 2 are gone by the time the objects are listed, and so are not traced. Under `as_array:` it is 52: the Range and Array the Hash is turned back into, and 2 more untraced. Under `:none`, reading the plain sample into Hashes, it is 15: the same, without the 30 and the `fields` Array.

### Hashes, and Arrays from them

Under `:none`, DSV splits a line as stdlib CSV does, and then puts each field into a Hash keyed by its position, in a block called once a field. Under `as_array:` it then reads them back out into a new Array, in another such block. `layers.rb`, on the plain sample:

| | seconds | objects a row |
|---|---|---|
| split alone | 0.054 | 15 |
| through a lambda | 0.067 | 15 |
| into a Hash | 0.170 | 16 |
| back to an Array | 0.285 | 20 |

So of `:none`'s 0.20 s into Hashes, 0.10 s is putting the fields into the Hash, and `as_array:` spends 0.11 s more taking them out again. Stdlib CSV, at 0.23 s, makes no Hash, but counts the quotes in each field in a `while` loop. TODO has the job under Speed, results unchanged: `as_array:` returning the split fields, which would bring `as_array:` close to the 0.07 s of the split through a lambda, without touching the Hash path.

### Fewer objects

Besides the jobs under Speed, results unchanged, these each leave results as they are:

- One String for a quoted field, as stdlib CSV makes: `piece[1..-2]`, with `gsub` only where the field holds `""`. This saves two Strings a quoted field.
- Lines read by `each(@row_separator, chomp: true)`, rather than chomped after.
- `parse_fields()` taking the selected columns as an Array rather than splatted.
- The Array `split` returns filled in place with each unwrapped field, as stdlib CSV does, rather than a new `fields` Array.

These would bring the quoted sample into Hashes from 48 objects a row to about 25, the Hash being the one more than stdlib CSV's 24; and the plain sample under `:none` from 15 to about 13.

### Writing

DSV makes 57 objects a row writing the files, where stdlib CSV makes 3, though it takes only about two fifths as long again. DSV writes Hash rows, and stdlib CSV was given Arrays, so the two are not alike; but most of the 54 is the writer's own, and none of the above touches it.

## Since 2011

0.9.9's README gave SimpleCSV as faster than FasterCSV, "~2-4x", and its speed test asserted it a third faster, reading `test/new/test_data.csv`: 1,000 rows of fifteen fields, most of them bare. `history.rb` reads that file, 50 times over, beside FasterCSV 1.5.4, the release of January 2011, and stdlib CSV 2.4.8, which is FasterCSV as it entered Ruby 1.9.3's standard library. FasterCSV is had by `gem fetch fastercsv -v 1.5.4`, and stdlib CSV 2.4.8 as `lib/csv.rb` at ruby/ruby's tag `v1_9_3_551`. FasterCSV refuses to load on Ruby 1.9 or later; with the refusal taken out, and Ruby 1.8's encoding argument to `Regexp.new`, `nil` by default, dropped, it reads the test data as stdlib CSV does.

On Ruby 4.0.7, arm64. Seconds, best of 10, then objects made a row:

| Reading | FasterCSV 1.5.4 | stdlib CSV 2.4.8 | SimpleCSV 0.9.9 | DSV 0.17.0 | stdlib CSV 3.3.7 |
|---|---|---|---|---|---|
| the 2011 test data, 50 times | 0.38, 43.9 | 0.37, 48.0 | 0.48, 43.9 | 0.27, 33.0 | 0.36, 39.0 |
| the files | 2.41, 48.2 | 2.30, 50.1 | 3.92, 55.5 | 2.07, 36.7 | 1.37, 24.3 |
| quoted | 1.40, 91 | 0.83, 58 | 1.78, 118 | 0.72, 48 | 0.40, 24 |
| mixed | 1.13, 71 | 0.83, 58 | 1.43, 87 | 0.69, 38 | 0.64, 36 |
| plain | 0.33, 22 | 0.44, 28 | 0.43, 17 | 0.33, 17 | 0.22, 14 |

On Ruby 4.0.7, 0.9.9 is slower than FasterCSV on every input. DSV 0.17.0 is faster than both of 2011's comparators on every input, and than stdlib CSV 3.3.7 on the 2011 test data; elsewhere stdlib CSV, rewritten in its 3.x releases, is ahead.

Since FasterCSV refuses Ruby 1.9, the 2011 figures were Ruby 1.8's. On Ruby 1.8.7-p374, the last 1.8, built for arm64 from its release source by basecamp/ruby-dev's recipe, Tk left out, FasterCSV unchanged and 1.8.7's own CSV read the same inputs but the files. Seconds, best of 10; Ruby 1.8 counts no objects allocated:

| Reading | stdlib CSV 1.8.7 | FasterCSV 1.5.4 | SimpleCSV 0.9.9 |
|---|---|---|---|
| the 2011 test data, 50 times | 4.48 | 0.95 | 0.65 |
| quoted | 3.70 | 2.83 | 2.25 |
| mixed | 3.67 | 2.32 | 2.22 |
| plain | 3.11 | 0.68 | 0.81 |

There 0.9.9 is faster than FasterCSV on all but plain rows, and reads its own test data in about two-thirds of FasterCSV's time. Its lead was lost to Ruby, not to a later version of its own: from 1.8.7 to 4.0.7, FasterCSV reads that data 2.5 times as fast, and 0.9.9 1.4 times.

The versions between, read on Ruby 4.0.7 as above:

| Reading | 0.9.9 | 0.11.0 | 0.11.4 | 0.12.4 | 0.12.9 | 0.16.2 | 0.16.3 | 0.17.0 |
|---|---|---|---|---|---|---|---|---|
| the 2011 test data, 50 times | 0.48, 43.9 | 0.50, 43.9 | 0.57, 54.8 | 0.38, 74.9 | 0.41, 70.9 | 0.43, 70.9 | 0.28, 33.0 | 0.27, 33.0 |
| the files | 3.92, 55.5 | 3.74, 55.5 | 4.18, 67.0 | 2.47, 88.3 | 2.54, 82.7 | 2.61, 82.7 | 2.02, 36.7 | 2.07, 36.7 |
| quoted | 1.78, 118 | 1.81, 118 | 2.16, 160 | 0.92, 128 | 0.89, 108 | 0.93, 108 | 0.71, 48 | 0.72, 48 |
| mixed | 1.43, 87 | 1.41, 87 | 1.55, 105 | 0.74, 83 | 0.81, 73 | 0.83, 73 | 0.68, 38 | 0.69, 38 |
| plain | 0.43, 17 | 0.44, 17 | 0.44, 20 | 0.42, 37 | 0.43, 37 | 0.42, 37 | 0.33, 17 | 0.33, 17 |

- To 0.11.0, a quoted field is tested by `=~ /^"/` and `=~ /"$/`, each making a MatchData where it matches, and unwrapped by two `sub`s, each making a String and another MatchData.
- 0.11.4, which chooses the parser at construction, makes 160 objects a quoted row.
- From 0.12.1, the regular expressions give way to `start_with?`, `end_with?`, `delete_prefix` and `delete_suffix`, and a quoted row takes under half the time. But `'"'`, not frozen, is a new String each time it is reached, twice for each bare field, so a plain row goes from 20 objects to 37.
- 0.16.3 freezes the literals: a quoted row goes from 108 objects to 48, and a plain one from 37 to 17.
