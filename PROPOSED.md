# dsv/PROPOSED.md

What is undecided, under a heading for each theme or change, a theme's heading matching ROADMAP.md's. Why each release is made is in ROADMAP.md; the jobs are in TODO. Not listed in the gemspec, so it does not ship with the gem.

## Work done on every row

Whether to add anything which is done on every row read or written, such as counting lines as they are read. With one read loop, checking whether the option is on costs every row something, even when it is off. With a loop of its own for the option, chosen when the DSV is created, as ROADMAP has `line_numbers:`, a row pays nothing when the option is off, but there is another loop to keep in step with the rest. Either way it makes DSV more complex, and is worth adding only where what it gives outweighs that.

## Checks on every row, opted into

An option turning on checks made on each row read or written, off by default. Which checks it carries, such as a row to be written which holds none of the columns raising, or `parse_row` checking its selection as `read` does; whether `field_count:` and `:rfc_4180` are among them; and its name, such as `strict:`.

## Arrays read directly

Whether `as_array:` returns the fields as they are split, rather than building a Hash and then an Array from it, as TODO has under Speed, results unchanged. Under `:none`, on rows of ten plain fields, splitting alone takes under half the time Hash rows take, where `as_array:` now takes two thirds as long again as Hash rows. The results are the same only where nothing is selected and either no columns are named or every row is as wide as the columns named, since `values_in_order()` pads a short row with nils and drops the extra fields of a long one. The path would be chosen once, when the DSV is created.

Rows read as Arrays carry no names, and writing takes Hash rows, so much of the rest of DSV does nothing for them. Whether reading arrays directly belongs in DSV, or is near enough a different library: one which reads fast and names nothing.

## Rows which contradict their declaration

- The option's name. `on_error:` was the first proposal. `unexpected:` fits the language of declarations, and covers a field count as well as quoting: `quote: :double, unexpected: :unspecified`.
- A chain, such as `[:unspecified, :skip]`, each step broader than the one before.
- `:collect`, a choice for the option: each row which contradicts its mode is kept with its line, reading goes on to the end, and there one error is raised holding them all, so that a file can be checked whole in one pass. Nothing is kept or checked on a row which keeps its mode. Whether the rows read are returned beside the error, and its name, such as `DSV::UnexpectedRows`.

## The scanner-based parser

Whether it replaces the string operations used now, once judged against them.

## Writing

- A row terminator inside a field: kept, quoted, or folded to a space.
- The encoding declared, and a transcode offered with any loss marked.
- Under `a`, which can't read the file, whether its header is read separately, so that rows given in another column order raise rather than land under the wrong names.
- Under `a` and `a+`, whether a row separator is written first where the file doesn't end in one, so that the first appended row doesn't join the last line.

## Different formats for reading and writing

Whether a DSV holds a format to write beside the one it reads, so that a file can be read in one format and written in another, in place under `r+` or from one source to another, with both given at `new`. One column separator, one row separator and one quote mode now serve both: either separator may be any String, a row separator other than a linefeed included. From 0.16.7 the quote mode and the row separator can be set after `new`, and from 0.17.0 the column separator, and once rows have been read what is set is used for writing, so the format can be changed between reading and writing, though not held beside the other.

- Write-side options beside the read ones: `write_column_separator:`, `write_row_separator:` and `write_quote:`, each defaulting to its read counterpart, so that what is read is written as it came unless told otherwise.
- In time, every other dimension of the format, such as the encoding, so that what is read and what is written can differ on all of them.
- Their names, and whether they come as prefixed keywords or as one Hash, such as `write: {quote: :double, row_separator: "\r\n"}`.
- Whether, from 2.0, a DSV's format is fixed at `new` instead, SimpleCSV having had every setter for it but the column separator's: the setters for the quote mode, the column and row separators and `header_row` retired, and a file written in another format by a new DSV built from one already read. The header could then be read when it is first wanted rather than at `new`, since nothing set afterwards could change how it reads.

## Duplicate headers

The option's name.

## The quote character apart from the mode

`quote_char:`, so that a mode declares how fields are quoted and the character is said separately. Whether it comes, and how it sits beside `:single`. Quotes are counted a byte at a time, which is cheapest, so any character of one byte in an ASCII-compatible encoding can be one; a character of more than one byte would want counting by character, which is slower, or to be refused.

## Unquoted empty fields

An option reading an unquoted empty field as `nil`, named as stdlib CSV's `nil_value:` and `empty_value:` are; without it, a value stays a String. Whether it comes, and its name.

## A drop-in for stdlib CSV

A dialect option, such as `dialect: :ruby_csv`, bundling stdlib CSV's choices, is an idea only. Not `quote: :stdlib`: the empty-field difference is about values, not quoting, and "like stdlib" would commit dsv to following every change stdlib makes.

## Selection as a keyword

- Its name, `only:` or `select:`, `columns:` being taken.
- Whether the positional form is kept or retired.
- `selected_columns:` renamed to match.

## Guessing

- `:infer`: the quote mode read off the first row, taken as an exemplar where the caller directs it, and then held to as a named mode is, so that the rest of the file reads fast: a later row which contradicts it raises, as it would had that mode been named. It would be the only mode besides those named and `:unspecified`.
- A fallback for `:infer` only where asked, as for any mode, by the option under Rows which contradict their declaration: `quote: :infer, unexpected: :unspecified` reads a row which contradicts the inferred mode as unspecified.
- Which row is the exemplar under `headers: true`: the header, or the first row beneath it, a header often being unquoted where the rows beneath are quoted.

## Byte-order marks and lone CRs

Whether either is default behaviour or an option.

Whether a Regexp is taken as a row separator, for reading only, as one is as a column separator. What it would mostly be asked for is any line ending, `/\r?\n|\r/`, which a lone CR taken as a row separator gives without one. Rows would be cut in Ruby rather than by `IO#each` in C, and a quoted field holding a row separator would want a buffer of dsv's own in place of `gets`.

## Split-and-unwrap

0.9.9's `:double` split a row and unwrapped each field, which reads rows of bare fields among quoted ones fast. Since 0.11.4 `:double` declares every field quoted. A mode for split-and-unwrap may come, if wanted, under a name saying what it declares.

## The names rows are keyed by

- Whether names given in `columns:` key the rows as they were given, so that `columns: [:x, :y]` reads rows keyed by `:x` and `:y`, as stdlib CSV's `headers:` given an Array does. Every name is made a String now. A selection only looks columns up, the rows keeping the names in force.
- Which key the rows where the names given mix Symbols and Strings.
- Whether rows read can come back keyed by Symbols, the header's names turned into them, as 0.0.9 put off; an option, Strings staying the default, and its name. stdlib CSV's nearest is `header_converters: :symbol`, which also downcases the names and turns spaces into underscores.

## Path or text

- How `DSV.new` is told whether a String is a path or text, once neither is inferred.
- Whether a String can be text under a mode which writes, so that rows can be appended to text held in memory. From 0.16.1 a String is a path under `w`, `w+`, `a` and `a+`, and text is appended to through a StringIO opened for appending.

## Streaming

Whether it comes sooner, in 1.x, as a call or an option of its own, `each` left as it is, so that no major is wanted for it.

How an error's line is found once the source is read only once. Rewinding the source and counting the lines up to the bad row is what `line_of()` does now, and could go on doing for a source which can be rewound. It costs nothing on a row which reads cleanly, but gives no line from a pipe or `$stdin`. Counting each line as it is read, as stdlib CSV's `lineno`, Python's `line_num`, Go's `FieldPos` and Rust's `Position` do, costs one increment per line read, a row continuing onto the next line counting each, and gives the line from any source. Whether to count at all is under Work done on every row.
