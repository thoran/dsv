# dsv_test.rb

# A specification of DSV's interface: what it does today and should go on
# doing, and what it should do and does not yet.  The second kind is skipped, the
# skip message naming the finding in the Handoff 0 closing note
# (dsv/closing-note.md) or the observation that it answers, so that the skip
# count is the fault list and each fix is one skip removed.
#
# Four findings have no example, since each waits on a decision that the test
# would prejudge: 5 (duplicate header names, Decision point 6), 9 (header_row as
# a class method, Decision point 9), 12 (selected_columns:, Decision point 8) and
# 17 (writing with no columns defined, Decision point 7).  An example whose skip
# message names a decision point states the option the closing note leans to
# and is provisional until the decision is recorded.
#
# The RFC 4180 cases are taken from stdlib CSV's parsing tests, rewritten here.
# One convention differs from CSV throughout: an empty field reads as "" rather
# than nil, as it does in DSV today.  Whether that stays is part of the
# open question of surface compatibility with CSV.

require_relative './helper'

DATA = "a,b,c\n1,2,3\n4,5,6\n"
KEYED = [{'a' => '1', 'b' => '2', 'c' => '3'}, {'a' => '4', 'b' => '5', 'c' => '6'}]
POSITIONAL = [{0 => '1', 1 => '2', 2 => '3'}, {0 => '4', 1 => '5', 2 => '6'}]
ARRAYS = [['1', '2', '3'], ['4', '5', '6']]

describe DSV do
  # A writer over a StringIO, returning what was written.
  def written(*arguments)
    io = StringIO.new
    csv = DSV.new(io, *arguments)
    yield csv
    io.string
  end

  # The rows a block-taking class method yields.
  def yielded(method, *arguments)
    rows = []
    DSV.send(method, *arguments){|row| rows << row}
    rows
  end

  # A temporary file holding DATA, given to the block by path.
  def with_file(contents = DATA)
    Dir.mktmpdir('DSV') do |directory|
      path = File.join(directory, 'data.csv')
      File.write(path, contents)
      yield path, directory
    end
  end

  # How many times a class's new is called while the block runs.
  def constructions(klass)
    count = 0
    original = klass.method(:new)
    klass.stub(:new, ->(*arguments, &block){count += 1; original.call(*arguments, &block)}){yield}
    count
  end

  # The files opened while the block runs.
  def files_opened
    files = []
    original = File.method(:new)
    File.stub(:new, ->(*arguments){original.call(*arguments).tap{|file| files << file}}){yield}
    files
  end

  describe ".read" do
    it "reads rows keyed by position when there is no header row" do
      _(DSV.read("1,2,3\n4,5,6\n")).must_equal POSITIONAL
    end

    it "reads rows keyed by column name when headers: is true" do
      _(DSV.read(DATA, headers: true)).must_equal KEYED
    end

    it "accepts header_row: and header: as spellings of headers:" do
      _(DSV.read(DATA, header_row: true)).must_equal KEYED
      _(DSV.read(DATA, header: true)).must_equal KEYED
    end

    it "keys by string, so header names are strings" do
      _(DSV.read(DATA, headers: true).first.keys).must_equal ['a', 'b', 'c']
    end

    it "reads rows as arrays when as_array: is true" do
      _(DSV.read(DATA, headers: true, as_array: true)).must_equal ARRAYS
      _(DSV.read("1,2,3\n4,5,6\n", as_array: true)).must_equal ARRAYS
    end

    it "names the columns of a headerless source from columns: given as an array" do
      _(DSV.read("1,2,3\n4,5,6\n", columns: [:x, :y, :z])).must_equal [{'x' => '1', 'y' => '2', 'z' => '3'}, {'x' => '4', 'y' => '5', 'z' => '6'}]
    end

    it "maps names to positions from columns: given as a hash" do
      rows = DSV.read("1,2,3\n4,5,6\n", columns: {x: 0, z: 2})
      _(rows.map{|row| row.values_at('x', 'z')}).must_equal [['1', '2'], ['4', '5']]
    end

    it "reads an empty source as no rows" do
      _(DSV.read('', headers: true)).must_equal []
    end

    it "yields each row instead of returning them when given a block" do
      _(yielded(:read, DATA, headers: true)).must_equal KEYED
    end

    it "is aliased read_csv" do
      _(DSV.read_csv(DATA, headers: true)).must_equal KEYED
    end

    it "selects columns given as arguments, as #read does" do
      _(DSV.read(DATA, 'a', headers: true)).must_equal [{'a' => '1'}, {'a' => '4'}]
      _(DSV.read(DATA, ['a', 'c'], headers: true)).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      _(yielded(:each, DATA, 'a', headers: true)).must_equal [{'a' => '1'}, {'a' => '4'}]
      _(yielded(:parse, DATA, 'b', headers: true)).must_equal [{'b' => '2'}, {'b' => '5'}]
    end

    it "selects columns named by Symbol as by String, keying the rows by the header's names" do
      _(DSV.read(DATA, :a, :c, headers: true)).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      _(DSV.read(DATA, [:a, 'c'], headers: true)).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      _(DSV.read(DATA, headers: true, selected_columns: [:b])).must_equal [{'b' => '2'}, {'b' => '5'}]
      _(DSV.read(DATA, :c, :a, headers: true, as_array: true)).must_equal [['1', '3'], ['4', '6']]
      _(yielded(:each, DATA, :a, headers: true)).must_equal [{'a' => '1'}, {'a' => '4'}]
    end

    it "gives only the columns selected under as_array:, in column order" do
      _(DSV.read(DATA, 'a', headers: true, as_array: true)).must_equal [['1'], ['4']]
      _(DSV.read(DATA, ['c', 'a'], headers: true, as_array: true)).must_equal [['1', '3'], ['4', '6']]
      _(DSV.read(DATA, headers: true, as_array: true, selected_columns: ['b'])).must_equal [['2'], ['5']]
      _(DSV.read("1,2,3\n4,5,6\n", 1, as_array: true)).must_equal [['2'], ['5']]
      _(DSV.read("a,a,b\n1,2,3\n", 'a', headers: true, as_array: true)).must_equal [['1', '2']]
      _(yielded(:each, DATA, 'a', headers: true, as_array: true)).must_equal [['1'], ['4']]
    end
  end

  describe ".parse" do
    it "reads like .read without a block" do
      _(DSV.parse(DATA, headers: true)).must_equal KEYED
    end

    it "yields each row with a block" do
      _(yielded(:parse, DATA, headers: true)).must_equal KEYED
    end

    it "is aliased parse_csv" do
      _(DSV.parse_csv(DATA, headers: true)).must_equal KEYED
    end
  end

  describe ".each" do
    it "yields each row" do
      _(yielded(:each, DATA, headers: true)).must_equal KEYED
    end

    it "returns the rows" do
      _(DSV.each(DATA, headers: true){|row| }).must_equal KEYED
    end

    it "is aliased foreach" do
      _(yielded(:foreach, DATA, headers: true)).must_equal KEYED
    end
  end

  describe ".collect, .select, .reject and .detect" do
    it "collects the block value for each row, also as map" do
      _(DSV.collect(DATA, headers: true){|row| row['a'].to_i}).must_equal [1, 4]
      _(DSV.map(DATA, headers: true){|row| row['a'].to_i}).must_equal [1, 4]
    end

    it "selects the rows for which the block is true, also as find_all and filter" do
      _(DSV.select(DATA, headers: true){|row| row['a'] == '4'}).must_equal [KEYED.last]
      _(DSV.find_all(DATA, headers: true){|row| row['a'] == '4'}).must_equal [KEYED.last]
      _(DSV.filter(DATA, headers: true){|row| row['a'] == '4'}).must_equal [KEYED.last]
    end

    it "rejects the rows for which the block is true" do
      _(DSV.reject(DATA, headers: true){|row| row['a'] == '4'}).must_equal [KEYED.first]
    end

    it "detects the first row for which the block is true, also as find" do
      _(DSV.detect(DATA, headers: true){|row| row['a'] == '4'}).must_equal KEYED.last
      _(DSV.find(DATA, headers: true){|row| row['a'] == '4'}).must_equal KEYED.last
    end

    it "detects nil when no row matches" do
      _(DSV.detect(DATA, headers: true){|row| false}).must_be_nil
    end

    it "returns an Enumerator without a block" do
      [:collect, :select, :reject, :detect].each{|method| _(DSV.send(method, DATA, headers: true)).must_be_instance_of Enumerator}
      _(DSV.select(DATA, headers: true).each{|row| row['a'] == '4'}).must_equal [KEYED.last]
      _(DSV.detect(DATA, headers: true).each{|row| row['a'] == '4'}).must_equal KEYED.last
    end
  end

  describe "the class methods, given a path" do
    it "close the file they open" do
      with_file do |path|
        [:each, :collect, :select, :reject, :detect, :read].each do |method|
          _(files_opened{DSV.send(method, path, headers: true){|row| true}}.map(&:closed?)).must_equal [true]
        end
        [:read, :header_row, :first_row, :attributes, :columns].each do |method|
          _(files_opened{DSV.send(method, path, headers: true)}.map(&:closed?)).must_equal [true]
        end
        _(files_opened{DSV.write(path, mode: 'r+', headers: true)}.map(&:closed?)).must_equal [true]
      end
    end

    it "close the file they open where the block leaves early" do
      with_file do |path|
        _(files_opened{DSV.each(path, headers: true){|row| break}}.map(&:closed?)).must_equal [true]
      end
    end

    it "return an Enumerator without a block, opening the file afresh on each pass and closing it" do
      with_file do |path|
        rows = nil
        files = files_opened do
          rows = DSV.each(path, headers: true)
          _(rows).must_be_instance_of Enumerator
          _(rows.to_a).must_equal KEYED
          _(rows.first).must_equal KEYED.first
        end
        _(files.map(&:closed?)).must_equal [true, true]
      end
    end

    it "leave open an IO given rather than a path" do
      io = StringIO.new(DATA)
      DSV.each(io, headers: true){|row| }
      _(io.closed?).must_equal false
    end
  end

  describe ".header_row, .first_row, .attributes and .columns" do
    it "header_row returns the header row as names, or nil without one" do
      _(DSV.header_row(DATA, headers: true)).must_equal ['a', 'b', 'c']
      _(DSV.header_row(DATA)).must_be_nil
    end

    it "first_row returns the first line, separator included" do
      _(DSV.first_row(DATA, headers: true)).must_equal "a,b,c\n"
    end

    it "attributes returns the column names in order, or nil without a header row" do
      _(DSV.attributes(DATA, headers: true)).must_equal ['a', 'b', 'c']
      _(DSV.attributes(DATA)).must_be_nil
    end

    it "columns returns the column names mapped to positions, or nil without a header row" do
      _(DSV.columns(DATA, headers: true)).must_equal({'a' => 0, 'b' => 1, 'c' => 2})
      _(DSV.columns(DATA)).must_be_nil
    end
  end

  describe ".parse_line" do
    it "splits one line into an array of fields" do
      _(DSV.parse_line("1,2,3\n")).must_equal ['1', '2', '3']
    end

    it "strips quotes from quoted fields" do
      _(DSV.parse_line("\"1\",\"2\"\n")).must_equal ['1', '2']
    end

    it "takes col_sep: and row_sep:" do
      _(DSV.parse_line("1\t2\t3\n", col_sep: "\t")).must_equal ['1', '2', '3']
      _(DSV.parse_line("1,2,3\r\n", row_sep: "\r\n")).must_equal ['1', '2', '3']
    end

    it "takes quote:" do
      _(DSV.parse_line("\"a\",b\n", quote: :none)).must_equal ['"a"', 'b']
      _(DSV.parse_line("\"a\",b\n", quote: 'none')).must_equal ['"a"', 'b']
      _(DSV.parse_line("\"a,b\",\"c\"\n", quote: :double)).must_equal ['a,b', 'c']
    end

    it "refuses an option it does not take, and an argument besides the row and its options" do
      error = _{DSV.parse_line("a,b\n", headers: true)}.must_raise ArgumentError
      _(error.message).must_include ':headers is not an option'
      _{DSV.parse_line("a,b\n", 1)}.must_raise ArgumentError
    end

    it "refuses a row separator which is not a String" do
      _{DSV.parse_line("a,b\n", row_separator: /\n/)}.must_raise ArgumentError
      _{DSV.parse_line("a,b\n", row_sep: /\n/)}.must_raise ArgumentError
    end

    it "leaves the caller's string as it was" do
      line = "1,2,3\n"
      DSV.parse_line(line)
      _(line).must_equal "1,2,3\n"
    end

    it "opens no file of the same name as the row" do
      Dir.mktmpdir('DSV') do |directory|
        Dir.chdir(directory) do
          ::File.write('1,2,3', "x\n")
          GC.disable
          _(DSV.parse_line('1,2,3')).must_equal ['1', '2', '3']
          _(ObjectSpace.each_object(::File).reject(&:closed?).collect{|file| ::File.basename(file.path)}).wont_include '1,2,3'
        ensure
          GC.enable
        end
      end
    end
  end

  describe "parsing per RFC 4180" do
    it "reads unquoted fields, quoted fields, an empty quoted field and a lone field" do
      _(DSV.parse_line("\t")).must_equal ["\t"]
      _(DSV.parse_line('foo')).must_equal ['foo']
      _(DSV.parse_line('""')).must_equal ['']
      _(DSV.parse_line('foo,"",baz')).must_equal ['foo', '', 'baz']
      _(DSV.parse_line('"1997","Ford","E350"')).must_equal ['1997', 'Ford', 'E350']
    end

    it "keeps spaces around a field, since they are part of it" do
      _(DSV.parse_line('1997, Ford , E350')).must_equal ['1997', ' Ford ', ' E350']
      _(DSV.parse_line('1997,Ford,E350," Super luxurious truck "')).must_equal ['1997', 'Ford', 'E350', ' Super luxurious truck ']
    end

    it "reads an empty field between or before others as an empty string" do
      _(DSV.parse_line('foo,,baz')).must_equal ['foo', '', 'baz']
      _(DSV.parse_line(',foo,bar')).must_equal ['', 'foo', 'bar']
    end

    it "reads a separator inside a quoted field" do
      _(DSV.parse_line('"a, b",c')).must_equal ['a, b', 'c']
    end

    it "reads a line break inside a quoted field of one line" do
      _(DSV.parse_line("foo,\"\r\n\",baz")).must_equal ['foo', "\r\n", 'baz']
      _(DSV.parse_line("foo,\"\n\",baz")).must_equal ['foo', "\n", 'baz']
    end

    it "reads a doubled quote inside a quoted field as one quote" do
      _(DSV.parse_line('"say ""hi""",2')).must_equal ['say "hi"', '2']
      _(DSV.parse_line('foo,"""bar""",baz')).must_equal ['foo', '"bar"', 'baz']
      _(DSV.parse_line('foo,"""",baz')).must_equal ['foo', '"', 'baz']
      _(DSV.parse_line('foo,"""""",baz')).must_equal ['foo', '""', 'baz']
    end

    it "reads a doubled quote just before a separator inside a quoted field" do
      _(DSV.parse_line('"He said ""no"", then left",x')).must_equal ['He said "no", then left', 'x']
      _(DSV.parse_line('"a"",""b",c')).must_equal ['a","b', 'c']
      _(DSV.read("\"a\"\",\"\"b\",\"c\"\n", quote: :double)).must_equal [{0 => 'a","b', 1 => 'c'}]
    end

    it "reads a trailing empty field as an empty string" do
      _(DSV.parse_line('foo,bar,')).must_equal ['foo', 'bar', '']
      _(DSV.parse_line(',')).must_equal ['', '']
      _(DSV.parse_line(',,')).must_equal ['', '', '']
    end

    it "reads more than one separator inside a quoted field, and a field that is only a separator" do
      _(DSV.parse_line('"a, b, c",d')).must_equal ['a, b, c', 'd']
      _(DSV.parse_line('","')).must_equal [',']
      _(DSV.parse_line('",",","')).must_equal [',', ',']
    end

    it "reads a quoted field holding the row separator as one field across lines" do
      _(DSV.read("a,b\n\"x\ny\",2\n", headers: true)).must_equal [{'a' => "x\ny", 'b' => '2'}]
    end
  end

  describe ".open" do
    it "returns an instance without a block" do
      csv = DSV.open(DATA, headers: true)
      _(csv).must_be_instance_of DSV
      _(csv.read).must_equal KEYED
    end

    it "yields the instance, closes it and returns it with a block" do
      given = nil
      returned = DSV.open(DATA, headers: true){|csv| given = csv}
      _(returned).must_be_same_as given
      _(given.instance_variable_get(:@source).closed?).must_equal true
    end

    it "keeps no instance in the class between calls" do
      DSV.open(DATA)
      _(DSV.instance_variable_defined?(:@csv_file)).must_equal false
    end
  end

  describe ".source_type" do
    it "is DSV::File for the path of an existing file and DSV::String for text" do
      with_file{|path| _(DSV.source_type(path)).must_equal DSV::File}
      _(DSV.source_type(DATA)).must_equal DSV::String
    end

    it "is DSV::File for any String under a mode which writes" do
      ['w', 'w+', 'a', 'a+', :append, 'write_only'].each{|mode| _(DSV.source_type('new.csv', mode)).must_equal DSV::File}
      ['r', 'r+', nil].each{|mode| _(DSV.source_type('new.csv', mode)).must_equal DSV::String}
    end
  end

  describe ".new" do
    it "takes an IO as the source directly" do
      _(DSV.new(StringIO.new(DATA), headers: true).read).must_equal KEYED
    end

    it "opens a path or text itself, constructing no DSV::File or DSV::String" do
      with_file{|path| _(constructions(DSV::File){DSV.new(path, headers: true).close}).must_equal 0}
      _(constructions(DSV::String){DSV.new(DATA, headers: true)}).must_equal 0
    end

    it "reads only the selected_columns: given at construction when a call selects none, a call's own selection winning" do
      csv = DSV.new(DATA, headers: true, selected_columns: ['a'])
      _(csv.read).must_equal [{'a' => '1'}, {'a' => '4'}]
      _(csv.read('b')).must_equal [{'b' => '2'}, {'b' => '5'}]
      _(DSV.new(DATA, headers: true, selected_columns: 'c').each.to_a).must_equal [{'c' => '3'}, {'c' => '6'}]
      _(DSV.read(DATA, headers: true, selected_columns: [0, 2])).must_equal [{0 => '1', 2 => '3'}, {0 => '4', 2 => '6'}]
    end

    it "exposes the options as accessors, quote defaulting to :unspecified" do
      csv = DSV.new(DATA, headers: true, mode: 'r', quote: :none, row_separator: "\n", as_array: false)
      _(csv.header_row).must_equal true
      _(csv.header_row?).must_equal true
      _(csv.mode).must_equal 'r'
      _(csv.quote).must_equal :unquoted
      _(csv.row_separator).must_equal "\n"
      _(csv.column_separator).must_equal ','
      _(csv.as_array).must_equal false
      _(DSV.new(DATA).header_row?).must_equal false
      _(DSV.new(DATA).quote).must_equal :unspecified
    end

    it "gives quote as the mode's name, whichever alias was given" do
      {nil => :unspecified, :unspecified => :unspecified, :none => :unquoted, 'none' => :unquoted, :double_quotes => :double, 'single' => :single, :single_quoted => :single}.each do |given, name|
        _(DSV.new(DATA, quote: given).quote).must_equal name
      end
      csv = DSV.new(DATA)
      csv.quote = :double_quoted
      _(csv.quote).must_equal :double
    end

    it "refuses a quote mode it does not know, naming those it does" do
      [:dubble, 'nonsense', :spacey_double, 'spacey_single', 1].each do |given|
        error = _{DSV.new(DATA, quote: given)}.must_raise ArgumentError
        _(error.message).must_include given.inspect
        _(error.message).must_include ':unquoted'
        _{DSV.new(DATA).quote = given}.must_raise ArgumentError
      end
    end

    it "refuses a row separator which is not a String, when it is given" do
      [/\r?\n/, :lf, 10, ["\n"]].each do |given|
        error = _{DSV.new(DATA, row_separator: given)}.must_raise ArgumentError
        _(error.message).must_include given.inspect
        _{DSV.new(DATA, row_sep: given)}.must_raise ArgumentError
        _{DSV.new(DATA).row_separator = given}.must_raise ArgumentError
      end
    end

    it "keeps its row separator where another is refused" do
      csv = DSV.new('a,b|1,2|', headers: true, row_separator: '|')
      _{csv.row_separator = /\|/}.must_raise ArgumentError
      _(csv.read).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "takes no row separator as the default, from new and row_separator= alike" do
      _(DSV.new(DATA, row_separator: nil).row_separator).must_equal "\n"
      csv = DSV.new(DATA, headers: true, row_separator: '|')
      csv.row_separator = nil
      _(csv.row_separator).must_equal "\n"
      _(csv.read).must_equal KEYED
    end

    it "refuses what it is given before opening the file, leaving it as it was" do
      refused = [[{mode: 'w', quote: :bogus}], [{mode: 'w', row_separator: /\n/}], [{mode: 'w', bogus: true}], ['r', {mode: 'w'}]]
      [DSV, DSV::File].each do |klass|
        refused.each do |arguments|
          with_file do |path, directory|
            _{klass.new(path, *arguments)}.must_raise ArgumentError
            _(File.read(path)).must_equal DATA
            absent = File.join(directory, 'absent.csv')
            _{klass.new(absent, *arguments)}.must_raise ArgumentError
            _(File.exist?(absent)).must_equal false
          end
        end
      end
    end

    it "refuses a file mode it does not know, naming those it does" do
      ['rx', :readwrite_only, 'appending'].each do |given|
        error = _{DSV.new(DATA, mode: given)}.must_raise ArgumentError
        _(error.message).must_include given.inspect
        _(error.message).must_include '"r+"'
      end
    end

    it "takes a file mode by any of its names, as a String or a Symbol" do
      {nil => 'r', 'r' => 'r', :readonly => 'r', 'read-write' => 'r+', :append => 'a'}.each do |given, mode|
        _(DSV.normalised_mode(given)).must_equal mode
      end
    end

    it "refuses an option it does not know, naming every one given and those it takes" do
      error = _{DSV.new(DATA, headres: true, colum_separator: ';')}.must_raise ArgumentError
      _(error.message).must_include ':headres, :colum_separator are not options'
      _(error.message).must_include ':column_separator'
      _{DSV.new(DATA, 'headers' => true)}.must_raise ArgumentError
    end

    it "refuses an argument besides the source and its options" do
      error = _{DSV.new(DATA, 'r', headers: true)}.must_raise ArgumentError
      _(error.message).must_include '"r"'
      _{DSV.header_row(DATA, :a, headers: true)}.must_raise ArgumentError
    end

    it "gives its own defaults frozen" do
      csv = DSV.new("a,b\n")
      _(csv.row_separator).must_be :frozen?
      _(csv.column_separator).must_be :frozen?
      _(csv.mode).must_be :frozen?
    end

    it "has its interface public and its internals private" do
      csv = DSV.new(DATA, headers: true)
      [:quote, :quote=, :column_separator, :column_separator=, :header_row=, :row_separator=, :close, :read, :read_header, :parse, :columns, :columns=, :repeated_names, :parse_row, :write, :write_header, :write_row, :each, :attributes, :attributes=, :header_row?, :first_row, :to_a].each{|name| _(csv.public_methods).must_include name}
      [:selection, :split_row, :split_on, :split_quoted, :split_wholly_quoted, :reassemble_wholly_quoted_fields, :parse_fields, :row_renderer, :forget_columns].each{|name| _(csv.private_methods).must_include name}
    end

    it "reads the header row under mode: given as a symbol or a long name" do
      _(DSV.new(DATA, headers: true, mode: :r).read).must_equal KEYED
      with_file{|path| _(DSV.new(path, headers: true, mode: :read_only).read).must_equal KEYED}
      with_file{|path| _(DSV.new(path, headers: true, mode: 'rw').read).must_equal KEYED}
    end
  end

  describe "#read" do
    it "returns the rows and keeps them in rows" do
      csv = DSV.new(DATA, headers: true)
      _(csv.rows).must_equal []
      _(csv.read).must_equal KEYED
      _(csv.rows).must_equal KEYED
    end

    it "selects columns by name, given singly or as an array" do
      _(DSV.new(DATA, headers: true).read('a')).must_equal [{'a' => '1'}, {'a' => '4'}]
      _(DSV.new(DATA, headers: true).read('a', 'c')).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      _(DSV.new(DATA, headers: true).read(['a', 'c'])).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
    end

    it "selects columns by Symbol as by String" do
      _(DSV.new(DATA, headers: true).read(:a, :c)).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      _(DSV.new(DATA, headers: true).read([:a, :c])).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      _(DSV.new(DATA, headers: true, as_array: true).read(:a)).must_equal [['1'], ['4']]
    end

    it "parse_row selects one row's columns by Symbol as by String" do
      _(DSV.new(DATA, headers: true).parse_row("1,2,3\n", :a, :c)).must_equal({'a' => '1', 'c' => '3'})
      _(DSV.new(DATA, headers: true).parse_row("1,2,3\n", 'a', 'c')).must_equal({'a' => '1', 'c' => '3'})
    end

    it "gives each row the columns selected as one list, however they were given" do
      [['a', 'c'], [['a', 'c']]].each do |selection|
        csv = DSV.new(DATA, headers: true)
        original = csv.method(:parse_fields)
        received = []
        csv.stub(:parse_fields, ->(fields, *columns){received << columns; original.call(fields, *columns)}){csv.read(*selection)}
        _(received).must_equal [['a', 'c'], ['a', 'c']]
      end
    end

    it "selects columns by position, keyed by position even under a header row" do
      _(DSV.new("1,2,3\n4,5,6\n").read(0, 2)).must_equal [{0 => '1', 2 => '3'}, {0 => '4', 2 => '6'}]
      _(DSV.new(DATA, headers: true).read(0, 2)).must_equal [{0 => '1', 2 => '3'}, {0 => '4', 2 => '6'}]
    end

    it "yields each row with a block, as does #parse" do
      rows = []
      DSV.new(DATA, headers: true).read{|row| rows << row}
      _(rows).must_equal KEYED
      _(DSV.new(DATA, headers: true).parse).must_equal KEYED
    end

    it "gives a short row only the columns it has" do
      _(DSV.read("a,b,c\n1,2\n", headers: true)).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "returns the same rows when read again" do
      csv = DSV.new(DATA, headers: true)
      csv.read
      _(csv.read).must_equal KEYED
    end

    it "refuses a selection naming a column which the header does not, naming those it does" do
      error = _{DSV.new(DATA, headers: true).read('a', 'x', :y)}.must_raise ArgumentError
      _(error.message).must_include '"x", "y" are not columns; give any of "a", "b", "c"'
      _{DSV.new(DATA, headers: true, as_array: true).read('x')}.must_raise ArgumentError
      _{DSV.read(DATA, headers: true, selected_columns: ['x'])}.must_raise ArgumentError
    end

    it "refuses a selection naming a column where no header or columns: names any" do
      error = _{DSV.read(DATA, selected_columns: ['a'])}.must_raise ArgumentError
      _(error.message).must_include 'no header'
    end

    it "selects by position whatever the header names" do
      _(DSV.read(DATA, selected_columns: [1])).must_equal [{1 => 'b'}, {1 => '2'}, {1 => '5'}]
    end
  end

  describe "#each" do
    it "selects from rows already read under as_array:, in column order" do
      csv = DSV.new(DATA, headers: true, as_array: true)
      csv.read
      _(csv.each(['c', 'a']).to_a).must_equal [['1', '3'], ['4', '6']]
    end

    it "yields each row, reading the source first if it has not been read" do
      rows = []
      DSV.new(DATA, headers: true).each{|row| rows << row}
      _(rows).must_equal KEYED
    end

    it "yields only the selected columns, before or after a read" do
      rows = []
      DSV.new(DATA, headers: true).each('a'){|row| rows << row}
      _(rows).must_equal [{'a' => '1'}, {'a' => '4'}]
      csv = DSV.new(DATA, headers: true)
      csv.read
      rows = []
      csv.each('a', 'c'){|row| rows << row}
      _(rows).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
    end

    it "selects columns by Symbol as by String, before or after a read" do
      _(DSV.new(DATA, headers: true).each(:a, :c).to_a).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      csv = DSV.new(DATA, headers: true)
      csv.read
      _(csv.each(:a, :c).to_a).must_equal [{'a' => '1', 'c' => '3'}, {'a' => '4', 'c' => '6'}]
      _(csv.each([:c, :a]).to_a).must_equal [{'c' => '3', 'a' => '1'}, {'c' => '6', 'a' => '4'}]
    end

    it "selects from rows keyed by Symbol, by Symbol or by String, keeping their keys" do
      csv = DSV.new('', columns: [:a, :b])
      csv.rows = [{a: 1, b: 2}]
      _(csv.each('a').to_a).must_equal [{a: 1}]
      _(csv.each(:a).to_a).must_equal [{a: 1}]
    end

    it "is aliased each_row and backs Enumerable" do
      _(DSV.include?(Enumerable)).must_equal true
      _(DSV.new(DATA, headers: true).map{|row| row['a']}).must_equal ['1', '4']
      _(DSV.new(DATA, headers: true).count).must_equal 2
      _(DSV.new(DATA, headers: true).first).must_equal KEYED.first
    end

    it "returns an enumerator without a block" do
      _(DSV.new(DATA, headers: true).each).must_be_kind_of Enumerator
      _(DSV.new(DATA, headers: true).each.to_a).must_equal KEYED
      _(DSV.new(DATA, headers: true).each('a').to_a).must_equal [{'a' => '1'}, {'a' => '4'}]
    end

    it "reads the source with the columns selected, not an Array of them" do
      [true, false].each do |as_array|
        [[], ['a'], ['a', 'c']].each do |selection|
          csv = DSV.new(DATA, headers: true, as_array: as_array)
          original = csv.method(:read_csv)
          received = nil
          csv.stub(:read_csv, ->(*arguments){received = arguments; original.call(*arguments)}){csv.each(*selection){}}
          _(received).must_equal selection
        end
      end
    end

    it "refuses a selection naming a column which the header does not, from rows already read" do
      csv = DSV.new(DATA, headers: true)
      csv.read
      _{csv.each('x').to_a}.must_raise ArgumentError
      _{DSV.each(DATA, 'x', headers: true).to_a}.must_raise ArgumentError
    end
  end

  describe "#to_a" do
    it "returns the rows as arrays in column order" do
      _(DSV.new(DATA, headers: true).to_a).must_equal ARRAYS
    end

    it "returns rows as read when as_array: is true" do
      _(DSV.new(DATA, headers: true, as_array: true).to_a).must_equal ARRAYS
    end

    it "returns the rows as arrays in position order when there are no columns" do
      _(DSV.new("1,2\n3,4\n").to_a).must_equal [['1', '2'], ['3', '4']]
    end
  end

  describe "#columns= and #attributes=" do
    it "columns= takes names in order, or a hash of name to position, as strings" do
      csv = DSV.new("1,2\n")
      csv.columns = [:p, :q]
      _(csv.columns).must_equal({'p' => 0, 'q' => 1})
      _(csv.attributes).must_equal ['p', 'q']
      _(csv.read).must_equal [{'p' => '1', 'q' => '2'}]
      csv = DSV.new("1,2\n")
      csv.columns = {p: 0, q: 1}
      _(csv.columns).must_equal({'p' => 0, 'q' => 1})
    end

    it "attributes= sets the columns, so rows read afterwards are keyed by the names given" do
      csv = DSV.new("1,2\n")
      csv.attributes = [:p, :q]
      _(csv.attributes).must_equal ['p', 'q']
      _(csv.columns).must_equal({'p' => 0, 'q' => 1})
      _(csv.read).must_equal [{'p' => '1', 'q' => '2'}]
    end

    it "attributes= replaces the names of a header, for reading and selecting" do
      csv = DSV.new("a,b\n1,2\n", headers: true)
      csv.attributes = ['x', 'y']
      _(csv.columns).must_equal({'x' => 0, 'y' => 1})
      _(csv.read).must_equal [{'x' => '1', 'y' => '2'}]
      _(csv.read('y')).must_equal [{'y' => '2'}]
      _{csv.read('a')}.must_raise ArgumentError
    end

    it "attributes= replaces the names of a header for a selection under as_array:" do
      csv = DSV.new("a,b\n1,2\n", headers: true, as_array: true)
      csv.attributes = ['x', 'y']
      _(csv.read('y')).must_equal [['2']]
    end

    it "attributes= gives the order in which the columns are written" do
      output = written(headers: true, quote: :none){|csv| csv.attributes = ['b', 'a']; csv.rows = [{'a' => '1', 'b' => '2'}]; csv.write}
      _(output).must_equal "b,a\n2,1\n"
    end

    it "attributes= given no names leaves rows keyed by position" do
      csv = DSV.new("1,2\n")
      csv.attributes = nil
      _(csv.attributes).must_be_nil
      _(csv.read).must_equal [{0 => '1', 1 => '2'}]
    end
  end

  describe "column separators on read" do
    it "reads a tab, given as column_separator: or col_sep:" do
      _(DSV.read("a\tb\n1\t2\n", headers: true, column_separator: "\t")).must_equal [{'a' => '1', 'b' => '2'}]
      _(DSV.read("a\tb\n1\t2\n", headers: true, col_sep: "\t")).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "reads a pipe and a semicolon" do
      _(DSV.read("a|b\n1|2\n", headers: true, column_separator: '|')).must_equal [{'a' => '1', 'b' => '2'}]
      _(DSV.read("a;b\n1;2\n", headers: true, column_separator: ';')).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "reads a multi-character separator" do
      _(DSV.read("a::b\n1::2\n", headers: true, column_separator: '::')).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "splits on each space where the separator is a space, an empty field between two and at either end" do
      _(DSV.read(" a  b \n", quote: :none, column_separator: ' ')).must_equal [{0 => '', 1 => 'a', 2 => '', 3 => 'b', 4 => ''}]
      _(DSV.read("a  b\n", column_separator: ' ')).must_equal [{0 => 'a', 1 => '', 2 => 'b'}]
      _(DSV.read("\"x y\"  2\n", column_separator: ' ')).must_equal [{0 => 'x y', 1 => '', 2 => '2'}]
      _(DSV.read("\"a\" \"\" \"b\"\n", quote: :double, column_separator: ' ')).must_equal [{0 => 'a', 1 => '', 2 => 'b'}]
      _{DSV.read("a  b\n", quote: :double, column_separator: ' ')}.must_raise DSV::UnquotedField
    end

    it "does not split on a tab where the separator is a space" do
      _(DSV.read("a\tb c\n", column_separator: ' ')).must_equal [{0 => "a\tb", 1 => 'c'}]
    end

    it "reads a regular expression separator" do
      _(DSV.read("a, b\n1,2\n", headers: true, column_separator: /,\s*/)).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "reads a regular expression separator with a quoted field holding the separator" do
      _(DSV.read("a,b\n\"x, y\",2\n", headers: true, column_separator: /,\s*/)).must_equal [{'a' => 'x, y', 'b' => '2'}]
      _(DSV.read("\"x,  y\",2\n", column_separator: /,\s*/)).must_equal [{0 => 'x,  y', 1 => '2'}]
    end

    it "reads a regular expression separator under quote: :double" do
      _(DSV.read("\"a\"; \"b\"\n\"x; y\";\"2\"\n", headers: true, quote: :double, column_separator: /;\s*/)).must_equal [{'a' => 'x; y', 'b' => '2'}]
    end

    it "reads a regular expression separator that captures, without the captures becoming fields" do
      _(DSV.read("1;2,3\n", quote: :none, column_separator: /(;|,)/)).must_equal [{0 => '1', 1 => '2', 2 => '3'}]
      _(DSV.read("\"x;y\",2\n", column_separator: /(;|,)/)).must_equal [{0 => 'x;y', 1 => '2'}]
    end

    it "reads a regular expression separator taking the spaces after it, unquoted or wholly quoted" do
      _(DSV.read("1, 2\n", quote: :none, column_separator: /,\s*/)).must_equal [{0 => '1', 1 => '2'}]
      _(DSV.read("'1';  '2'\n", quote: :single, column_separator: /;\s*/)).must_equal [{0 => '1', 1 => '2'}]
    end
  end

  describe "row separators on read" do
    it "reads CRLF, given as row_separator: or row_sep:, and by default" do
      _(DSV.read("a,b\r\n1,2\r\n", headers: true, row_separator: "\r\n")).must_equal [{'a' => '1', 'b' => '2'}]
      _(DSV.read("a,b\r\n1,2\r\n", headers: true, row_sep: "\r\n")).must_equal [{'a' => '1', 'b' => '2'}]
      _(DSV.read("a,b\r\n1,2\r\n", headers: true)).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "reads any other row separator" do
      _(DSV.read('a,b|1,2|', headers: true, row_separator: '|')).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "reads a blank line as an empty row" do
      _(DSV.read("a,b\n\n1,2\n", headers: true)).must_equal [{}, {'a' => '1', 'b' => '2'}]
    end
  end

  describe "quoting on read" do
    it "strips quotes from quoted fields and headers by default" do
      _(DSV.read("a,b\n\"x\",\"2\"\n", headers: true)).must_equal [{'a' => 'x', 'b' => '2'}]
      _(DSV.read("\"a\",\"b\"\n1,2\n", headers: true)).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "keeps a separator inside a quoted field by default" do
      _(DSV.read("a,b\n\"x, y\",2\n", headers: true)).must_equal [{'a' => 'x, y', 'b' => '2'}]
    end

    it "keeps the quotes under quote: :none" do
      _(DSV.read("a,b\n\"x\",\"2\"\n", headers: true, quote: :none)).must_equal [{'a' => '"x"', 'b' => '"2"'}]
    end

    it "reads a quote mode given as a String as its Symbol, as writing does" do
      _(DSV.read("a,b\n\"x\",\"2\"\n", headers: true, quote: 'none')).must_equal [{'a' => '"x"', 'b' => '"2"'}]
      _(DSV.read("\"a\",\"b\"\n\"x\",\"2\"\n", headers: true, quote: 'double')).must_equal [{'a' => 'x', 'b' => '2'}]
    end

    it "strips the quotes under quote: :double, every row wholly quoted, the header included" do
      _(DSV.read("\"a\",\"b\"\n\"x\",\"2\"\n", headers: true, quote: :double)).must_equal [{'a' => 'x', 'b' => '2'}]
      _(DSV.read("\"a\",\"b\"\n\"say \"\"hi\"\"\",\"2\"\n", headers: true, quote: :double)).must_equal [{'a' => 'say "hi"', 'b' => '2'}]
      _(DSV.read("\"a\",\"\"\n", quote: :double)).must_equal [{0 => 'a', 1 => ''}]
    end

    it "keeps every position of a repeated header name in columns, the name at each position in attributes" do
      _(DSV.columns("a,a,b\n1,2,3\n", headers: true)).must_equal({'a' => [0, 1], 'b' => 2})
      _(DSV.attributes("a,a,b\n1,2,3\n", headers: true)).must_equal ['a', 'a', 'b']
      _(DSV.columns(",,b\n1,2,3\n", headers: true)).must_equal({'' => [0, 1], 'b' => 2})
      _(DSV.attributes(",,b\n1,2,3\n", headers: true)).must_equal ['', '', 'b']
    end

    it "reads the values under a repeated header name as an Array, one per position, in order" do
      _(DSV.read("a,a,b\n1,2,3\n4,5,6\n", headers: true)).must_equal [{'a' => ['1', '2'], 'b' => '3'}, {'a' => ['4', '5'], 'b' => '6'}]
      _(DSV.read(",,b\n1,2,3\n", headers: true)).must_equal [{'' => ['1', '2'], 'b' => '3'}]
      _(DSV.new("a,a,b\n1,2,3\n", headers: true).read('a')).must_equal [{'a' => ['1', '2']}]
    end

    it "spreads a repeated name's Array back over its positions in to_a, as_array and write" do
      _(DSV.new("a,a,b\n1,2,3\n", headers: true).to_a).must_equal [['1', '2', '3']]
      _(DSV.read("a,a,b\n1,2,3\n", headers: true, as_array: true)).must_equal [['1', '2', '3']]
      output = written(headers: true, columns: ['a', 'a', 'b'], quote: :none){|csv| csv.rows = [{'a' => ['1', '2'], 'b' => '3'}]; csv.write}
      _(output).must_equal "a,a,b\n1,2,3\n"
      _(written(columns: ['a', 'a', 'b'], quote: :none){|csv| csv.write_row('a' => 'x', 'b' => '3')}).must_equal "x,x,3\n"
    end

    it "writes a repeated name from the rows' keys where no columns are defined, each of its values in a field of its own" do
      _(written(headers: true, quote: :none){|csv| csv.rows = [{'a' => ['1', '2'], 'b' => '3'}]; csv.write}).must_equal "a,a,b\n1,2,3\n"
      _(written(headers: true){|csv| csv.rows = DSV.read("a,a,b\n1,2,3\n", headers: true); csv.write}).must_equal "\"a\",\"a\",\"b\"\n\"1\",\"2\",\"3\"\n"
    end

    it "reads a doubled quote as one quote in a row" do
      _(DSV.read("a,b\n\"say \"\"hi\"\"\",2\n", headers: true)).must_equal [{'a' => 'say "hi"', 'b' => '2'}]
    end

    it "reads a trailing empty field as an empty string under its column" do
      _(DSV.read("a,b,c\n1,2,\n", headers: true)).must_equal [{'a' => '1', 'b' => '2', 'c' => ''}]
      _(DSV.read("1,2,\n")).must_equal [{0 => '1', 1 => '2', 2 => ''}]
    end

    it "keeps every separator inside a quoted field in a row" do
      _(DSV.read("\"x, y, z\",2\n")).must_equal [{0 => 'x, y, z', 1 => '2'}]
    end

    it "keeps a separator inside a quoted field under quote: :double" do
      _(DSV.read("\"a\",\"b\"\n\"x, y\",\"2\"\n", headers: true, quote: :double)).must_equal [{'a' => 'x, y', 'b' => '2'}]
    end

    it "reads a field holding quote-separator-quote under quote: :double, the row read in full" do
      _(DSV.read("\"a\"\",\"\"b\",\"c\"\n", quote: :double)).must_equal [{0 => 'a","b', 1 => 'c'}]
    end

    it "raises UnquotedField on a row under quote: :double with a field not quoted, where 0.12.5 to 0.12.15 read it as unspecified" do
      _{DSV.read("\"a\",b,\"c\"\n", quote: :double)}.must_raise DSV::UnquotedField
      _{DSV.read("1,\"x\"\n", quote: :double)}.must_raise DSV::UnquotedField
      _{DSV.read("\"a\",\"b\",c\n", quote: :double)}.must_raise DSV::UnquotedField
      _{DSV.read("\"a\",,\"c\"\n", quote: :double)}.must_raise DSV::UnquotedField
      _{DSV.read("a,b\n\"x\",\"2\"\n", headers: true, quote: :double)}.must_raise DSV::UnquotedField
      _{DSV.parse_line('"a",b', quote: :double)}.must_raise DSV::UnquotedField
    end

    it "names the line and the mode of a row which breaks quote: :double" do
      error = _{DSV.read("\"a\",\"b\"\n\"x\",\"2\"\n\"y\",3\n", quote: :double)}.must_raise DSV::UnquotedField
      _(error.line).must_equal 3
      _(error.mode).must_equal :double
      _(error.message).must_include 'line 3'
      error = _{DSV.read("a,b\n\"x\",\"2\"\n", headers: true, quote: :double)}.must_raise DSV::UnquotedField
      _(error.line).must_equal 1
    end

    it "raises errors about the data under DSV::Error, UnquotedField under UnexpectedRow" do
      _(DSV::UnquotedField.ancestors).must_include DSV::UnexpectedRow
      _(DSV::UnexpectedRow.ancestors).must_include DSV::Error
      _(DSV::UnterminatedQuote.ancestors).must_include DSV::Error
      _{DSV.read("\"a\",b\n", quote: :double)}.must_raise DSV::Error
    end

    it "reads a quoted field holding the row separator as one field across lines under quote: :double, as DSV writes it" do
      _(DSV.read("\"x\ny\",\"2\"\n\"z\",\"3\"\n", quote: :double)).must_equal [{0 => "x\ny", 1 => '2'}, {0 => 'z', 1 => '3'}]
      _(DSV.read("\"a\",\"x\n,y\",\"z\"\n", quote: :double)).must_equal [{0 => 'a', 1 => "x\n,y", 2 => 'z'}]
      output = written(headers: true, columns: ['a', 'b']){|csv| csv.rows = [{'a' => "x\ny", 'b' => '2'}]; csv.write}
      _(DSV.read(output, headers: true, quote: :double)).must_equal [{'a' => "x\ny", 'b' => '2'}]
    end

    it "reads under quote: :single as under :double, with a single quote" do
      _(DSV.parse_line("'a,b','c'", quote: :single)).must_equal ['a,b', 'c']
      _(DSV.read("'a','b'\n'it''s','2'\n", headers: true, quote: :single)).must_equal [{'a' => "it's", 'b' => '2'}]
      _(DSV.read("'a'',''b','c'\n", quote: :single_quoted)).must_equal [{0 => "a','b", 1 => 'c'}]
      _(DSV.read("'x\ny','2'\n", quote: 'single')).must_equal [{0 => "x\ny", 1 => '2'}]
      _(DSV.read("'a'; 'b'\n'x; y';'2'\n", headers: true, quote: :single_quotes, column_separator: /;\s*/)).must_equal [{'a' => 'x; y', 'b' => '2'}]
    end

    it "reads a double quote as data under quote: :single, and a single quote as data with no mode named" do
      _(DSV.parse_line("'\"a\"','b'", quote: :single)).must_equal ['"a"', 'b']
      _(DSV.parse_line("'a','b'")).must_equal ["'a'", "'b'"]
    end

    it "raises UnquotedField on a row under quote: :single with a field not quoted, naming its line and the mode" do
      _{DSV.parse_line("O'Brien,'x'", quote: :single)}.must_raise DSV::UnquotedField
      _{DSV.read("'a',b,'c'\n", quote: :single)}.must_raise DSV::UnquotedField
      _{DSV.read("\"a\",\"b\"\n", quote: :single)}.must_raise DSV::UnquotedField
      error = _{DSV.read("'a','b'\n'y',3\n", quote: :single)}.must_raise DSV::UnquotedField
      _(error.line).must_equal 2
      _(error.mode).must_equal :single
      _{DSV.read("'x','abc\n", quote: :single)}.must_raise DSV::UnterminatedQuote
    end

    it "reads back what it writes under quote: :single" do
      output = written(headers: true, columns: ['a', 'b'], quote: :single){|csv| csv.rows = [{'a' => "it's, here", 'b' => "x\ny"}]; csv.write}
      _(DSV.read(output, headers: true, quote: :single)).must_equal [{'a' => "it's, here", 'b' => "x\ny"}]
    end

    it "reads back what it writes with a space after each separator, under each mode" do
      quoted = [{'a' => 'x, y', 'b' => "it's \"so\""}]
      {unquoted: [{'a' => 'x;y', 'b' => '2'}], double: quoted, single: quoted}.each do |mode, rows|
        output = written(headers: true, columns: ['a', 'b'], quote: mode, column_separator: ', '){|csv| csv.rows = rows; csv.write}
        _(DSV.read(output, headers: true, quote: mode, column_separator: ', ')).must_equal rows
      end
    end

    it "raises UnquotedField under :double with a space after each separator on a field which is not quoted" do
      error = _{DSV.read("\"a\", \"b\"\n\"1\", 2\n", headers: true, quote: :double, column_separator: ', ')}.must_raise DSV::UnquotedField
      _(error.mode).must_equal :double
      _(error.line).must_equal 2
    end

    it "reads with the quote of a mode set after construction" do
      csv = DSV.new("'a','b'\n")
      csv.quote = :single
      _(csv.read).must_equal [{0 => 'a', 1 => 'b'}]
    end

    it "reads quoted fields without making a new copy of the quote character each time it is used" do
      csv = DSV.new(%Q{"a","b"\n"c","d"\n})
      quotes = []
      GC.disable
      begin
        ObjectSpace.trace_object_allocations do
          csv.read
          ObjectSpace.each_object(::String){|s| quotes << s if ['"', '""'].include?(s) && ObjectSpace.allocation_sourcefile(s).to_s.end_with?('dsv.rb')}
        end
      ensure
        GC.enable
      end
      _(quotes).must_be_empty
    end
  end

  # Input which is not RFC 4180, read to the default rule: a quote is structure only where it opens a field, and a field it opens which does not close raises UnterminatedQuote.
  describe "quoting on read, where the input is malformed" do
    it "reads a quote which does not open a field as data" do
      _(DSV.parse_line('a"b"c,d')).must_equal ['a"b"c', 'd']
      _(DSV.parse_line('a, "b,c"')).must_equal ['a', ' "b', 'c"']
    end

    it "reads a stray quote in an unquoted field as data, without taking in the next line" do
      _(DSV.read("12\" pizza,9.99\nnext,row\n", as_array: true)).must_equal [['12" pizza', '9.99'], ['next', 'row']]
      _{DSV.read("12\" pizza,9.99\nnext,row\n", as_array: true, quote: :double)}.must_raise DSV::UnquotedField
    end

    it "reads a quoted field across lines after a stray quote in the same row" do
      _(DSV.read("a\"b,\"c\nd\"\n", as_array: true)).must_equal [['a"b', "c\nd"]]
      _{DSV.read("a\"b,\"c\nd\"\n", as_array: true, quote: :double)}.must_raise DSV::UnquotedField
    end

    it "raises UnterminatedQuote on a quoted field which does not close" do
      _{DSV.read("\"abc,d\n")}.must_raise DSV::UnterminatedQuote
      _{DSV.read("\"ab\"c,d\n")}.must_raise DSV::UnterminatedQuote
      _{DSV.read("\"x\",\"abc\n", quote: :double)}.must_raise DSV::UnterminatedQuote
      _{DSV.read("\"x\",\"y\"\",\"\"\n", quote: :double)}.must_raise DSV::UnterminatedQuote
      _{DSV.parse_line('x,"abc')}.must_raise DSV::UnterminatedQuote
    end

    it "names the line on which the row holding the unterminated field began" do
      error = _{DSV.read("a,b\n\"c\nd\",e\nf,\"g\nh\n")}.must_raise DSV::UnterminatedQuote
      _(error.line).must_equal 4
      _(error.message).must_include 'line 4'
      error = _{DSV.read("name,note\nAda,\"unclosed\n", headers: true)}.must_raise DSV::UnterminatedQuote
      _(error.line).must_equal 2
    end
  end

  describe "#write" do
    it "writes each row in column order, double-quoted by default" do
      output = written(columns: [:a, :b]){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}
      _(output).must_equal "\"1\",\"2\"\n"
    end

    it "writes the header row first when headers: is true, and is aliased write_csv" do
      output = written(headers: true, columns: [:a, :b]){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write_csv}
      _(output).must_equal "\"a\",\"b\"\n\"1\",\"2\"\n"
    end

    it "writes unquoted under quote: :none, :unquoted or the string none, and single-quoted under :single" do
      _(written(headers: true, columns: [:a, :b], quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "a,b\n1,2\n"
      _(written(columns: [:a, :b], quote: :unquoted){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "1,2\n"
      _(written(columns: [:a, :b], quote: 'none'){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "1,2\n"
      _(written(columns: [:a, :b], quote: :single){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "'1','2'\n"
    end

    it "writes single-quoted under :single_quoted, :single_quotes or their strings, and double-quoted under :double_quoted and :double_quotes" do
      [:single_quoted, :single_quotes, 'single_quoted', 'single_quotes'].each do |quote|
        _(written(columns: [:a, :b], quote: quote){|csv| csv.write_row('a' => 1, 'b' => 2)}).must_equal "'1','2'\n"
      end
      [:double_quoted, :double_quotes].each do |quote|
        _(written(columns: [:a, :b], quote: quote){|csv| csv.write_row('a' => 1, 'b' => 2)}).must_equal "\"1\",\"2\"\n"
      end
    end

    it "writes with the quote of a mode set between writes" do
      output = written(columns: [:a, :b]){|csv| csv.write_row('a' => 1, 'b' => 2); csv.quote = :unquoted; csv.write_row('a' => 3, 'b' => 4)}
      _(output).must_equal "\"1\",\"2\"\n3,4\n"
    end

    it "writes only the selected columns" do
      output = written(columns: [:a, :b, :c]){|csv| csv.rows = [{'a' => 1, 'b' => 2, 'c' => 3}]; csv.write('a', 'c')}
      _(output).must_equal "\"1\",\"3\"\n"
    end

    it "writes rows keyed by Symbol as rows keyed by String" do
      _(written(columns: [:a, :b], quote: :none){|csv| csv.rows = [{a: 1, b: 2}, {a: 3, b: 4}]; csv.write}).must_equal "1,2\n3,4\n"
      _(written(headers: true, columns: ['a', 'b'], quote: :none){|csv| csv.rows = [{a: 1, b: 2}]; csv.write}).must_equal "a,b\n1,2\n"
      _(written(columns: [:a, :b], quote: :none){|csv| csv.write_row(a: 1, b: 2)}).must_equal "1,2\n"
      _(written(columns: [:a, :b, :a], quote: :none){|csv| csv.rows = [{a: [1, 3], b: 2}]; csv.write}).must_equal "1,2,3\n"
    end

    it "selects the columns to write by Symbol or by String, whichever the rows are keyed by" do
      _(written(columns: [:a, :b, :c], quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2, 'c' => 3}]; csv.write(:a, :c)}).must_equal "1,3\n"
      _(written(columns: [:a, :b, :c], quote: :none){|csv| csv.rows = [{a: 1, b: 2, c: 3}]; csv.write('a', 'c')}).must_equal "1,3\n"
      _(written(columns: [:a, :b, :c], quote: :none){|csv| csv.rows = [{a: 1, b: 2, c: 3}]; csv.write(:a, :c)}).must_equal "1,3\n"
    end

    it "gives each row the columns selected as one list, however they were given" do
      [['a', 'c'], [['a', 'c']]].each do |selection|
        received = []
        written(columns: [:a, :b, :c]) do |csv|
          csv.rows = [{'a' => 1, 'b' => 2, 'c' => 3}, {'a' => 4, 'b' => 5, 'c' => 6}]
          original = csv.method(:write_row)
          csv.stub(:write_row, ->(row, *columns){received << columns; original.call(row, *columns)}){csv.write(*selection)}
        end
        _(received).must_equal [['a', 'c'], ['a', 'c']]
      end
    end

    it "writes what it read back, so a source round-trips" do
      output = written(headers: true, columns: [:a, :b]){|csv| csv.rows = DSV.read("a,b\n1,2\n", headers: true); csv.write}
      _(DSV.read(output, headers: true)).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "write_row and write_header write one row and the header row" do
      _(written(columns: [:a, :b]){|csv| csv.write_row('a' => 'x', 'b' => 'y')}).must_equal "\"x\",\"y\"\n"
      _(written(columns: [:a, :b]){|csv| csv.write_header}).must_equal "\"a\",\"b\"\n"
    end

    it "quotes a value holding a separator, and leaves it bare under quote: :none" do
      _(written(columns: [:a, :b]){|csv| csv.write_row('a' => 'x, y', 'b' => 'z')}).must_equal "\"x, y\",\"z\"\n"
      _(written(columns: [:a, :b], quote: :none){|csv| csv.write_row('a' => 'x, y', 'b' => 'z')}).must_equal "x, y,z\n"
    end

    it "doubles a quote inside a quoted value, per RFC 4180" do
      _(written(columns: [:a, :b]){|csv| csv.write_row('a' => 'say "hi"', 'b' => 'z')}).must_equal "\"say \"\"hi\"\"\",\"z\"\n"
    end

    it "writes the selected column names as the header row" do
      output = written(headers: true, columns: [:a, :b, :c], quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2, 'c' => 3}]; csv.write('a', 'c')}
      _(output).must_equal "a,c\n1,3\n"
      output = written(headers: true, columns: [:a, :b, :c]){|csv| csv.rows = [{'a' => 1, 'b' => 2, 'c' => 3}]; csv.write('a', 'c')}
      _(output).must_equal "\"a\",\"c\"\n\"1\",\"3\"\n"
    end

    it "writes a nil value as an empty field, keeping the columns in place" do
      output = written(columns: [:a, :b, :c]){|csv| csv.rows = [{'a' => 1, 'b' => nil, 'c' => 3}]; csv.write}
      _(output).must_equal "\"1\",\"\",\"3\"\n"
      _(written(columns: [:a, :b, :c], quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => nil, 'c' => 3}]; csv.write}).must_equal "1,,3\n"
    end

    it "writes rows keyed by position in their own order when no columns are defined, with no header" do
      _(written(quote: :none){|csv| csv.rows = [{0 => 1, 1 => 2}]; csv.write}).must_equal "1,2\n"
      _(written(headers: true, quote: :none){|csv| csv.rows = DSV.read("1,2\n3,4\n"); csv.write}).must_equal "1,2\n3,4\n"
    end

    it "takes the columns, and the header, from the first row's keys when rows are keyed by name and no columns are defined" do
      _(written(headers: true, quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}, {'a' => 3, 'b' => 4}]; csv.write}).must_equal "a,b\n1,2\n3,4\n"
      _(written(quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "1,2\n"
    end

    it "takes the columns, and the header, from the first row's keys when they are Symbols and no columns are defined" do
      _(written(headers: true, quote: :none){|csv| csv.rows = [{a: 1, b: 2}, {a: 3, b: 4}]; csv.write}).must_equal "a,b\n1,2\n3,4\n"
      _(written(quote: :none){|csv| csv.rows = [{a: 1, b: 2}]; csv.write}).must_equal "1,2\n"
    end

    it "writes with the column and row separators given, as it reads with them, and round-trips them" do
      _(written(columns: [:a, :b], column_separator: "\t", quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "1\t2\n"
      _(written(columns: [:a, :b], row_separator: "\r\n", quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "1,2\r\n"
      output = written(headers: true, columns: [:a, :b], column_separator: '|', row_separator: "\r\n"){|csv| csv.rows = [{'a' => 'x|y', 'b' => '2'}]; csv.write}
      _(DSV.read(output, headers: true, column_separator: '|', row_separator: "\r\n")).must_equal [{'a' => 'x|y', 'b' => '2'}]
    end

    it "writes a space after each separator where the column separator has one, under each mode" do
      _(written(columns: [:a, :b], quote: :none, column_separator: ', '){|csv| csv.write_row('a' => 1, 'b' => 2)}).must_equal "1, 2\n"
      _(written(columns: [:a, :b], quote: :double, column_separator: ', '){|csv| csv.write_row('a' => 1, 'b' => 2)}).must_equal "\"1\", \"2\"\n"
      _(written(columns: [:a, :b], quote: :single, column_separator: ', '){|csv| csv.write_row('a' => 1, 'b' => 2)}).must_equal "'1', '2'\n"
    end

    it "writes double-quoted under :unspecified" do
      _(written(columns: [:a, :b], quote: :unspecified){|csv| csv.write_row('a' => 1, 'b' => 2)}).must_equal "\"1\",\"2\"\n"
    end

    it "refuses to write with a regular expression separator, there being no one string to write between fields" do
      error = _{written(columns: [:a, :b], column_separator: /,\s*/){|csv| csv.write_row('a' => 1, 'b' => 2)}}.must_raise ArgumentError
      _(error.message).must_match(/Regexp/)
    end

    it "refuses a selection naming a column not among the columns, naming those which are" do
      error = _{written(columns: [:a, :b]){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write(:a, :x)}}.must_raise ArgumentError
      _(error.message).must_include '"x" is not a column; give any of "a", "b"'
      _{written{|csv| csv.rows = [{'a' => 1}]; csv.write('x')}}.must_raise ArgumentError
      _{written{|csv| csv.rows = [[1, 2]]; csv.write('a')}}.must_raise ArgumentError
    end
  end

  describe "the format set after construction" do
    it "reads the header and the rows under a quote mode set before reading" do
      csv = DSV.new(%Q{"a",b\n"1",2\n}, headers: true)
      csv.quote = :unquoted
      _(csv.read).must_equal [{'"a"' => '"1"', 'b' => '2'}]
    end

    it "reads the header and the rows with a row separator set before reading" do
      csv = DSV.new("a,b|1,2|", headers: true)
      csv.row_separator = '|'
      _(csv.read).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "reads the header and the rows with a column separator set before reading" do
      csv = DSV.new("a;b\n1;2\n", headers: true)
      csv.column_separator = ';'
      _(csv.read).must_equal [{'a' => '1', 'b' => '2'}]
      csv = DSV.new(%Q{"a";"b"\n"1;2";"3"\n}, headers: true, quote: :double)
      csv.column_separator = ';'
      _(csv.read).must_equal [{'a' => '1;2', 'b' => '3'}]
      csv = DSV.new("a; b\n1; 2\n", headers: true, quote: :none)
      csv.column_separator = '; '
      _(csv.read).must_equal [{'a' => '1', 'b' => '2'}]
    end

    it "reads a header row or not as header_row is set before reading" do
      csv = DSV.new("a,b\n1,2\n")
      csv.header_row = true
      _(csv.read).must_equal [{'a' => '1', 'b' => '2'}]
      csv = DSV.new("a,b\n1,2\n", headers: true)
      csv.header_row = false
      _(csv.read).must_equal [{0 => 'a', 1 => 'b'}, {0 => '1', 1 => '2'}]
    end

    it "reads the header afresh even where the columns were asked for first" do
      csv = DSV.new("a,b|1,2|", headers: true)
      csv.columns
      csv.row_separator = '|'
      _(csv.columns).must_equal({'a' => 0, 'b' => 1})
    end

    it "keeps the columns given, whatever is set before reading" do
      csv = DSV.new(%Q{"1",2\n}, columns: ['x', 'y'])
      csv.quote = :unquoted
      csv.header_row = false
      _(csv.read).must_equal [{'x' => '"1"', 'y' => '2'}]
    end

    it "writes under a quote mode, column separator, row separator and header_row set before writing" do
      _(written(columns: [:a, :b]){|csv| csv.quote = :single; csv.write_row('a' => 1, 'b' => 2)}).must_equal "'1','2'\n"
      _(written(columns: [:a, :b], quote: :none){|csv| csv.column_separator = "\t"; csv.write_row('a' => 1, 'b' => 2)}).must_equal "1\t2\n"
      _(written(columns: [:a, :b], quote: :none, column_separator: ', '){|csv| csv.write_row('a' => 1, 'b' => 2); csv.column_separator = '; '; csv.write_row('a' => 3, 'b' => 4)}).must_equal "1, 2\n3; 4\n"
      _(written(columns: [:a, :b], quote: :none){|csv| csv.row_separator = "\r\n"; csv.write_row('a' => 1, 'b' => 2)}).must_equal "1,2\r\n"
      _(written(columns: [:a, :b], quote: :none){|csv| csv.header_row = true; csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "a,b\n1,2\n"
      _(written(headers: true, columns: [:a, :b], quote: :none){|csv| csv.header_row = false; csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}).must_equal "1,2\n"
    end

    it "reads with the format given and writes with the format set after reading, under r+" do
      with_file("a,b\n1,2\n") do |path|
        DSV.open(path, mode: 'r+', headers: true){|csv| csv.rows = csv.read; csv.quote = :unquoted; csv.column_separator = ';'; csv.row_separator = "\r\n"; csv.write}
        _(File.read(path)).must_equal "a;b\r\n1;2\r\n"
      end
    end
  end

  describe "DSV::String" do
    it "reads a string, and .open behaves as DSV.open" do
      _(DSV::String.new(DATA, headers: true).read).must_equal KEYED
      _(DSV::String.open(DATA, headers: true){|csv| csv.read}).must_be_instance_of DSV::String
    end

    it ".open constructs one instance" do
      _(constructions(DSV::String){DSV::String.open(DATA){|csv| }}).must_equal 1
    end

    it "refuses what it is given before making a StringIO" do
      [[{quote: :bogus}], [{row_separator: /\n/}], [{bogus: true}], ['r']].each do |arguments|
        made = constructions(StringIO){_{DSV::String.new(DATA, *arguments)}.must_raise ArgumentError}
        _(made).must_equal 0
      end
    end
  end

  describe "DSV::File" do
    it "reads a file by path" do
      with_file{|path| _(DSV.read(path, headers: true)).must_equal KEYED}
      with_file{|path| _(DSV::File.new(path, headers: true).read).must_equal KEYED}
    end

    it "defaults the mode to r, reports it as Ruby's File spells it, and takes permissions:" do
      with_file do |path|
        _(DSV::File.new(path).mode).must_equal 'r'
        _(DSV::File.new(path, mode: :read_only).mode).must_equal 'r'
        _(DSV::File.new(path, mode: 'rw').mode).must_equal 'r+'
        _(DSV.new(path, mode: 'append').mode).must_equal 'a'
        _(DSV::File.new(path, permissions: 0644).permissions).must_equal 0644
      end
    end

    it "reads the header row under a+ and has no columns under w or w+" do
      with_file{|path| _(DSV.new(path, mode: 'a+', headers: true).columns).must_equal({'a' => 0, 'b' => 1, 'c' => 2})}
      with_file{|path| _(DSV.new(path, mode: 'w', headers: true).columns).must_be_nil}
      with_file{|path| _(DSV.new(path, mode: 'w+', headers: true).columns).must_be_nil}
    end

    it "writes an existing file under w, and appends under a" do
      with_file do |path|
        DSV.open(path, mode: 'w', headers: true, columns: [:a, :b], quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}
        _(File.read(path)).must_equal "a,b\n1,2\n"
      end
      with_file do |path|
        DSV.open(path, mode: 'a', columns: [:a, :b, :c], quote: :none){|csv| csv.rows = [{'a' => 7, 'b' => 8, 'c' => 9}]; csv.write}
        _(File.read(path)).must_equal "a,b,c\n1,2,3\n4,5,6\n7,8,9\n"
      end
    end

    it "appends under a or a+ to a file with a header without writing it again, and writes it to an empty file" do
      with_file do |path|
        DSV.open(path, mode: 'a+', headers: true, quote: :none){|csv| csv.rows = [{'a' => '7', 'b' => '8', 'c' => '9'}]; csv.write}
        _(File.read(path)).must_equal "a,b,c\n1,2,3\n4,5,6\n7,8,9\n"
      end
      with_file do |path|
        DSV.open(path, mode: 'a', headers: true, columns: [:a, :b, :c], quote: :none){|csv| csv.rows = [{'a' => 7, 'b' => 8, 'c' => 9}]; csv.write}
        _(File.read(path)).must_equal "a,b,c\n1,2,3\n4,5,6\n7,8,9\n"
      end
      with_file('') do |path|
        DSV.open(path, mode: 'a', headers: true, columns: [:a, :b], quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}
        _(File.read(path)).must_equal "a,b\n1,2\n"
      end
      with_file('') do |path|
        DSV.open(path, mode: 'a+', headers: true, quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}
        _(File.read(path)).must_equal "a,b\n1,2\n"
      end
    end

    it "rewrites a file in place under r+ when the rows are read, changed and written" do
      with_file do |path|
        DSV.open(path, mode: 'r+', headers: true, quote: :none){|csv| csv.rows = csv.read.map{|row| row.merge('a' => 'X')}; csv.write}
        _(File.read(path)).must_equal "a,b,c\nX,2,3\nX,5,6\n"
      end
    end

    it "leaves a file as it was under r+ when the selection to be written is refused" do
      with_file do |path|
        _{DSV.open(path, mode: 'r+', headers: true, quote: :none){|csv| csv.write(:x)}}.must_raise ArgumentError
        _(File.read(path)).must_equal "a,b,c\n1,2,3\n4,5,6\n"
      end
    end

    it "DSV.open yields the instance and closes the file" do
      with_file do |path|
        given = nil
        DSV.open(path, headers: true){|csv| given = csv}
        _(given.instance_variable_get(:@source).closed?).must_equal true
      end
    end

    it "writes a new file by name under w, w+, a and a+" do
      ['w', 'w+', 'a', 'a+'].each do |mode|
        with_file do |path, directory|
          new_path = File.join(directory, 'new.csv')
          DSV.open(new_path, mode: mode, headers: true, columns: [:a, :b], quote: :none){|csv| csv.rows = [{'a' => 1, 'b' => 2}]; csv.write}
          _(File.read(new_path)).must_equal "a,b\n1,2\n"
        end
      end
    end

    it "leaves a file as it was when read under r+ without a write, whichever way it is read" do
      with_file do |path|
        DSV.open(path, mode: 'r+', headers: true){|csv| csv.read}
        _(File.read(path)).must_equal DATA
      end
      with_file do |path|
        _(DSV.new(path, mode: 'r+', headers: true).count).must_equal 2
        _(File.read(path)).must_equal DATA
      end
    end

    it "replaces the file under r+ on write, reading the rows first if they have not been read" do
      with_file do |path|
        DSV.open(path, mode: 'r+', headers: true, quote: :none){|csv| csv.write}
        _(File.read(path)).must_equal DATA
      end
      with_file do |path|
        DSV.open(path, mode: 'r+', headers: true, quote: :none){|csv| csv.rows = [{'a' => 'X', 'b' => 'Y', 'c' => 'Z'}]; csv.write}
        _(File.read(path)).must_equal "a,b,c\nX,Y,Z\n"
      end
    end

    it ".open constructs one instance, opening the file once" do
      with_file{|path| _(constructions(DSV::File){DSV::File.open(path){|csv| }}).must_equal 1}
    end

    it "expands the path it is given" do
      with_file do |path, directory|
        _(DSV::File.new(File.join(directory, '.', 'data.csv')).filename).must_equal path
      end
    end
  end

  describe "require" do
    def required(feature)
      lib = File.expand_path('../lib', __dir__)
      script = "require '#{feature}'; print [DSV::File, DSV::String].collect(&:superclass).inspect"
      output, warnings, _status = Open3.capture3(RbConfig.ruby, '-w', '-I', lib, '-e', script)
      [output, warnings.lines.grep(/#{Regexp.escape(lib)}/)]
    end

    ['dsv', 'DSV/File', 'DSV/String'].each do |feature|
      it "loads #{feature} with warnings on, warning of nothing in its own files and giving both subclasses" do
        _(required(feature)).must_equal ['[DSV, DSV]', []]
      end
    end
  end
end
