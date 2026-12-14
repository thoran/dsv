# dsv

Delimiter-separated values for Ruby: CSV and its relatives, read and written with any delimiter on either side, in three small files.

This began in November 2006 as `csv2to`, became `CSVFile`, then `SimpleCSV`, and was a personal library for twenty years before it was a gem. The 2011 case for it against the CSV parsers of the day was that it was smaller, cleaner, faster, and gave keyed access to a row's columns. The first, second and fourth still hold; the third is measured, not claimed, and will be reported when it is.


## Installation

Add this line to your application's Gemfile:

```ruby
gem 'dsv'
```

or install it directly:

```shell
$ gem install dsv
```


## Usage

### Reading

A row is a plain Hash keyed by the header, so it merges, serialises and compares as a Hash does:

```ruby
require 'dsv'

DSV.read('people.csv', headers: true)
# => [{"name" => "Ada", "born" => "1815"}, {"name" => "Charles", "born" => "1791"}]
```

Without a header row the keys are positions:

```ruby
DSV.read("1,2,3\n4,5,6\n")
# => [{0 => "1", 1 => "2", 2 => "3"}, {0 => "4", 1 => "5", 2 => "6"}]
```

With `as_array: true` each row is an Array of its values in column order, the form stdlib CSV gives:

```ruby
DSV.read("1,2,3\n4,5,6\n", as_array: true)
# => [["1", "2", "3"], ["4", "5", "6"]]
```

A String that names an existing file is read as a file; any other String is read as text. Under `w`, `w+`, `a` or `a+` a String is always a path, so that a file not yet there can be written by name.

`DSV::File` takes a String as a path and `DSV::String` as text, without guessing, and each can be required on its own:

```ruby
require 'DSV/File'

DSV::File.read('people.csv', headers: true)
```

### Selecting columns

Name the columns wanted, by name or by position, and the rows hold only those:

```ruby
DSV.read('people.csv', 'name', headers: true)
# => [{"name" => "Ada"}, {"name" => "Charles"}]

DSV.read('people.csv', headers: true, selected_columns: ['name'])
```

A Symbol names a column as its String does, and the rows are keyed by the header's names, Strings:

```ruby
DSV.read('people.csv', :name, :born, headers: true)
# => [{"name" => "Ada", "born" => "1815"}, {"name" => "Charles", "born" => "1791"}]
```

Under `as_array:` the Arrays hold the columns selected, in column order. A name which the header does not hold raises `ArgumentError`, naming those it does, as does any name where there is no header and `columns:` names none; a position is taken as given.

### Enumerating from the class

The Enumerable calls are available on a source directly, each taking the same options:

```ruby
DSV.each('people.csv', headers: true){|row| puts row['name']}
DSV.select('people.csv', headers: true){|row| row['born'] < '1800'}
DSV.detect('people.csv', headers: true){|row| row['name'] == 'Ada'}
DSV.collect('people.csv', headers: true){|row| row['name'].upcase}
```

`foreach`, `map`, `find_all`, `filter` and `find` are aliases. Each closes the file it opens. Without a block, each returns an Enumerator, which opens the file again on each pass, so `DSV.each('people.csv', headers: true).each_slice(100)` works as it would on any Enumerable.

### Any delimiter

The column separator is a String or a Regexp; the row separator is a String, and anything else given as one raises `ArgumentError`:

```ruby
DSV.read('people.tsv', headers: true, column_separator: "\t")
DSV.read('people.txt', headers: true, column_separator: /,\s*/)
DSV.read('people.csv', headers: true, row_separator: "\r\n")
```

A String is split on exactly as given: a space splits on each space, two in a row leaving an empty field between them, rather than on runs of whitespace as `String#split(' ')` does. `col_sep:` and `row_sep:` are accepted as spellings of those. Writing takes the same two options, so a file round-trips through whatever it was read with. A Regexp says what may be read as a separator, not what to write, so writing with one raises `ArgumentError`; give a String to write.

### Quoting

With no mode named, the mode is `:unspecified`, and quoting follows RFC 4180: a quoted field may hold the separator or the row separator, a doubled quote inside it reads as one quote, and a row's quotes are read only when the row holds one. Naming a mode is faster, since each is a direct string operation on the contract it names, chosen once, when the mode is set:

```ruby
DSV.read('plain.csv', headers: true, quote: :unquoted)  # no field is quoted; quotes are data
DSV.read('quoted.csv', headers: true, quote: :double)   # every field is quoted, as DSV writes them
DSV.read('single.csv', headers: true, quote: :single)   # every field is quoted with a single quote
```

A named mode is held to: under `:double` every field of every row is quoted, the header's included. A row with a field which isn't raises `DSV::UnquotedField`, whose `line` is the line its row began on and `mode` the mode in force. To read a file whose quoting varies, name no mode, or `:unspecified`. Under `:single` every field is single-quoted and held to as under `:double`, so a double quote is data; under `:unspecified`, a single quote is data.

`:none` is another name for `:unquoted`, and `:double_quoted`, `:double_quotes`, `:single_quoted` and `:single_quotes` for `:double` and `:single`. `quote` gives the mode's name, whichever was given. Any other name raises `ArgumentError`, naming those there are.

A space after each separator is part of the column separator, so `column_separator: ', '` reads and writes `a, b` under any mode, as SimpleCSV's spacey modes wrote it.

Input which isn't RFC 4180 is read to one rule. A quote opens a field only at the start of one, so a quote anywhere else, as in `12" pizza`, is data. A quoted field closes only at a quote followed by the separator or the end of the row, so one which doesn't close by the end of the source, as `"abc` or `"ab"c` doesn't, raises `DSV::UnterminatedQuote`, whose `line` is the line its row began on.

Every error about the data is a `DSV::Error`: `UnterminatedQuote`, and `UnexpectedRow`, a row which contradicts its mode, of which `UnquotedField` is one kind. A mistake in what is given is an `ArgumentError`: an option, file mode or quote mode not known, a row separator which is not a String, an argument which `new` does not take, or a selection naming a column not among the columns. What `new` refuses, it refuses before opening a file, so that the file is left as it was.

### Writing

Set the columns, give the rows as Hashes, and write:

```ruby
DSV.open('out.csv', mode: 'w', headers: true, columns: ['name', 'born']) do |dsv|
  dsv.rows = [{'name' => 'Ada', 'born' => 1815}]
  dsv.write
end
# out.csv:
# "name","born"
# "Ada","1815"
```

Every field is quoted, which is the `:double` contract on the way back in, and a quote inside a value is doubled. `quote: :unquoted` writes bare values, and `:single` uses single quotes. A `nil` writes as an empty field. Rows may be keyed by Strings or by Symbols, the first row's keys deciding which for every row, and columns may be named by either. Rows without columns defined are written from their own keys, and if the keys are names they become the header:

```ruby
DSV.open('out.csv', mode: 'w', headers: true) do |dsv|
  dsv.rows = [{name: 'Ada', born: 1815}, {name: 'Charles', born: 1791}]
  dsv.write
end
# out.csv:
# "name","born"
# "Ada","1815"
# "Charles","1791"
```

Under `r+` a file is read, changed and written back in place; reading never alters the file, and the first write replaces it:

```ruby
DSV.open('people.csv', mode: 'r+', headers: true) do |dsv|
  dsv.rows = dsv.read.collect{|row| row.merge('born' => row['born'].to_i + 1)}
  dsv.write
end
```

The quote mode, the column and row separators and `header_row` can each be set after `new`. Set before any rows are read, each is used for reading, the header included, unless `columns:` gave the columns; set once rows have been read, each is used for writing, and the header read stands. So a file can be read in one format and written back in another.

Under `a` or `a+`, rows are added at the end, and a header is written only to an empty file. `a+` reads the header, so rows keyed by name go in the file's column order; `a` can't read it, so they go in the order `columns:` gives:

```ruby
DSV.open('people.csv', mode: 'a+', headers: true) do |dsv|
  dsv.rows = [{'name' => 'Grace', 'born' => '1906'}]
  dsv.write
end
```

### Repeated header names

Where the header repeats a name, `columns` maps the name to every position and the row holds the values under that name as an Array, in position order:

```ruby
DSV.columns("a,a,b\n1,2,3\n", headers: true)  # => {"a" => [0, 1], "b" => 2}
DSV.read("a,a,b\n1,2,3\n", headers: true)     # => [{"a" => ["1", "2"], "b" => "3"}]
```

So a value is a String, or an Array where the header repeats the name. `Array(row['a'])` reads a column that may be either, and `repeated_names` says which names those are. Writing spreads an Array back over its positions.

### One line

```ruby
DSV.parse_line("1,\"2,3\",4\n")  # => ["1", "2,3", "4"]
```


## What it is not

There are no converters, no `Row` or `Table` classes, and no encoding handling: a value is always a String, a row is always a Hash. Anything wanted beyond that is in `TODO`, in the order it is likely to arrive.


## License

MIT. See `LICENSE`.
