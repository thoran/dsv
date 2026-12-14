# dsv.rb
# DSV

# frozen_string_literal: true

# Description: Delimiter-separated values: reading and writing CSV and its relatives, tabulated data to and from files and strings, with any delimiter on either side.

require 'stringio'

require 'DSV/VERSION'
require 'DSV/Error'
require 'DSV/UnterminatedQuote'
require 'DSV/UnexpectedRow'
require 'DSV/UnquotedField'

class DSV
  autoload :File, 'DSV/File'
  autoload :String, 'DSV/String'

  QUOTE_MODES = {
    unspecified: :unspecified,
    unquoted: :unquoted, none: :unquoted,
    double: :double, double_quoted: :double, double_quotes: :double,
    single: :single, single_quoted: :single, single_quotes: :single
  }

  FILE_MODES = {
    %w{r read_only read-only readonly} => 'r',
    %w{r+ rw read_write read-write readwrite} => 'r+',
    %w{w write_only write-only writeonly} => 'w',
    %w{w+} => 'w+',
    %w{a append} => 'a',
    %w{a+} => 'a+'
  }.flat_map{|names, mode| names.collect{|name| [name, mode]}}.to_h

  OPTIONS = [
    :as_array,
    :col_sep, :column_separator,
    :columns,
    :header, :header_row, :headers,
    :mode,
    :permissions,
    :quote,
    :row_sep, :row_separator,
    :selected_columns
  ]

  class << self
    def extract_options(args)
      args.last.is_a?(::Hash) ? args.pop : {}
    end

    def normalised_mode(mode)
      FILE_MODES.fetch((mode || 'r').to_s) do
        raise ::ArgumentError, "#{mode.inspect} is not a file mode; give one of #{FILE_MODES.keys.collect(&:inspect).join(', ')}"
      end
    end

    def validate_options(options, known = OPTIONS)
      return if options.empty?
      unknown = options.keys - known
      return if unknown.empty?
      copula = unknown.count > 1 ? 'are not options' : 'is not an option'
      raise ::ArgumentError, "#{unknown.collect(&:inspect).join(', ')} #{copula}; give any of #{known.collect(&:inspect).join(', ')}"
    end

    def source_type(source, mode = nil)
      if ['w', 'w+', 'a', 'a+'].include?(normalised_mode(mode)) || ::File.exist?(source)
        DSV::File
      else
        DSV::String
      end
    end

    def open(source, *args, &block)
      csv_file = new(source, *args)
      if block
        begin
          yield csv_file
          csv_file
        ensure
          csv_file.close
        end
      else
        csv_file
      end
    end

    def each(source, *args, &block)
      return to_enum(:each, source, *args) unless block
      options = DSV.extract_options(args)
      opened(source, options){|dsv| dsv.each(*args, &block)}
    end
    alias_method :foreach, :each

    def collect(source, *args, &block)
      each(source, *args).collect(&block)
    end
    alias_method :map, :collect

    def select(source, *args, &block)
      each(source, *args).select(&block)
    end
    alias_method :find_all, :select
    alias_method :filter, :select

    def reject(source, *args, &block)
      each(source, *args).reject(&block)
    end

    def detect(source, *args, &block)
      each(source, *args).detect(&block)
    end
    alias_method :find, :detect

    def read(source, *args, &block)
      if block
        parse(source, *args, &block)
      else
        options = DSV.extract_options(args)
        opened(source, options){|dsv| dsv.read_csv(*args)}
      end
    end
    alias_method :read_csv, :read

    def parse(source, *args, &block)
      if block
        each(source, *args, &block)
      else
        read(source, *args)
      end
    end
    alias_method :parse_csv, :parse

    def write(source, *args)
      opened(source, *args, &:write_csv)
    end
    alias_method :write_csv, :write

    def header_row(source, *args)
      opened(source, *args, &:attributes)
    end

    def first_row(source, *args)
      opened(source, *args, &:first_row)
    end

    def attributes(source, *args)
      opened(source, *args, &:attributes)
    end

    def columns(source, *args)
      opened(source, *args, &:columns)
    end

    def parse_line(raw_row, *args) # For stdlib CSV compatibility.
      options = DSV.extract_options(args)
      raise ::ArgumentError, "parse_line takes a row and options, not #{args.collect(&:inspect).join(', ')}" unless args.empty?
      DSV.validate_options(options, [:col_sep, :column_separator, :quote, :row_sep, :row_separator])
      row_separator = options[:row_separator] || options[:row_sep] || "\n"
      column_separator = options[:column_separator] || options[:col_sep] || ','
      sc = DSV::String.new(raw_row, quote: options[:quote], as_array: true, row_separator: row_separator, column_separator: column_separator)
      sc.parse_row(raw_row)
    end

    private

    def opened(source, *args)
      dsv = new(source, *args)
      yield dsv
    ensure
      dsv.close if dsv && source.is_a?(::String)
    end
  end # class << self

  include Enumerable

  attr_accessor(
    :as_array,
    :mode,
    :selected_columns,
    :rows
  )

  attr_reader(
    :column_separator,
    :header_row,
    :quote,
    :row_separator
  )

  def column_separator=(column_separator)
    @column_separator = column_separator
    @quoted_separators = nil
    @render_row = nil
    forget_columns
  end

  def header_row=(header_row)
    @header_row = header_row
    forget_columns
  end

  def quote=(quote)
    @quote = QUOTE_MODES.fetch((quote || :unspecified).to_s.to_sym){raise ::ArgumentError, "#{quote.inspect} is not a quote mode; give one of #{QUOTE_MODES.keys.collect(&:inspect).join(', ')}"}
    @render_row = nil
    forget_columns
  end

  def row_separator=(row_separator)
    row_separator ||= "\n"
    raise ::ArgumentError, "#{row_separator.inspect} is not a row separator; give a String" unless row_separator.is_a?(::String)
    @row_separator = row_separator
    forget_columns
  end

  def close
    @source.close
  end

  def read(*selected_columns, &block)
    selected_columns = selection(selected_columns)
    validate_selection(selected_columns)
    if block
      parse(*selected_columns, &block)
    else
      read_header
      @rows = []
      @source.each(@row_separator){|raw_row| @rows << parse_fields(row_fields(raw_row), *selected_columns)}
      @rows
    end
  end
  alias_method :read_csv, :read

  def read_header
    columns
    @header_read = true
    if header_row?
      (@source.rewind; @source.gets(@row_separator))
    else
      @source.rewind
    end
  end
  alias_method :read_csv_header, :read_header

  def parse(*selected_columns, &block)
    if block
      each(*selected_columns, &block)
    else
      read(*selected_columns)
    end
  end
  alias_method :parse_csv, :parse

  def columns
    return @columns if defined?(@columns)
    @columns = (
      if header_row? && ['r', 'r+', 'a+'].include?(@mode) && (first_row = first_row?)
        columns, i = {}, -1
        (split_row(first_row) || raise(UnterminatedQuote.new(1))).each do |column_name|
          columns[column_name] = columns.key?(column_name) ? [*columns[column_name], i += 1] : (i += 1)
        end
        columns
      else
        nil
      end
    )
  rescue UnexpectedRow => error
    error.line = 1
    raise
  end

  def columns=(*column_order)
    @columns_given = true
    @columns = {}
    @attributes = @repeated_names = nil
    column_order = column_order.flatten.compact
    if column_order[0].is_a?(Hash)
      column_order[0].each{|column_name, column_position| @columns[column_name.to_s] = column_position}
    else
      i = -1
      column_order.each{|column| @columns[column.to_s] = @columns.key?(column.to_s) ? [*@columns[column.to_s], i += 1] : (i += 1)}
    end
  end

  def repeated_names
    @repeated_names ||= (columns || {}).select{|name, position| position.is_a?(::Array)}.keys
  end

  def parse_row(raw_row, *selected_columns)
    parse_fields(split_row(raw_row) || raise(UnterminatedQuote.new(1)), *column_names(selected_columns))
  rescue UnexpectedRow => error
    error.line = 1
    raise
  end

  def write(*selected_columns)
    selected_columns.flatten!
    read_csv if @mode == 'r+' && !@rows[0]
    self.columns = @rows[0].flat_map{|name, value| value.is_a?(::Array) ? ::Array.new(value.size, name) : name} if blank?(columns) && keyed_by_name?(@rows[0])
    validate_selection(column_names(selected_columns))
    empty_source if @mode == 'r+'
    write_header(*selected_columns) if header_row? && attributes && writes_header?
    each{|row| write_row(row, *selected_columns)}
  end
  alias_method :write_csv, :write

  def write_header(*selected_columns)
    selected_columns.flatten!
    names = selected_columns.empty? ? attributes : selected_columns
    write_values(names)
  end
  alias_method :write_csv_header, :write_header

  def write_row(row, *selected_columns)
    selected_columns.flatten!
    values = (
      if !selected_columns.empty?
        row.values_at(*row_keys(row, selected_columns))
      elsif attributes
        values_in_order(row, row_keys(row, attributes))
      else
        row.values
      end
    )
    write_values(values)
  end
  alias_method :write_csv_row, :write_row

  def each(*selected_columns)
    return to_enum(:each, *selected_columns) unless block_given?
    selected_columns = selection(selected_columns)
    if @rows[0]
      validate_selection(selected_columns) if columns
      if selected_columns.empty?
        @rows.each{|row| yield row}
      elsif @as_array
        @rows.each{|row| yield row.values_at(*positions(selected_columns))}
      else
        @rows.each do |row|
          yield row_keys(row, selected_columns).inject({}){|hash, key| hash[key] = row[key]; hash}
        end
      end
    else
      if selected_columns.empty? || @as_array
        read_csv(*selected_columns).each{|row| yield row}
      else
        read_csv(*selected_columns).each do |row|
          yield selected_columns.inject({}){|hash, column_name| hash[column_name] = row[column_name]; hash}
        end
      end
    end
  end
  alias_method :each_row, :each

  def attributes
    @attributes ||= (
      if blank?(columns)
        nil
      else
        a = []
        columns.each do |k,v|
          case v
          when Array
            v.each{|e| a << [k, e]}
          else
            a << [k, v]
          end
        end
        a.sort{|a,b| a[1] <=> b[1]}.collect{|a| a[0]}
      end
    )
  end

  def attributes=(attributes)
    self.columns = attributes
  end

  def header_row?
    @header_row
  end

  def first_row
    @source.rewind
    return_value = @source.gets(@row_separator)
    @source.rewind
    return_value
  end
  alias_method :first_row?, :first_row

  def to_a
    read_csv unless @rows[0]
    if @as_array
      @rows
    elsif blank?(@columns)
      @rows.collect(&:values)
    else
      @rows.collect{|row| values_in_order(row)}
    end
  end

  private

  def initialize(source, *args)
    options = DSV.extract_options(args)
    raise ::ArgumentError, "new takes a source and options, not #{args.collect(&:inspect).join(', ')}" unless args.empty?
    DSV.validate_options(options)
    self.row_separator = options[:row_separator] || options[:row_sep]
    self.quote = options[:quote]
    @source = open_source(source, options)
    @header_row = options[:header_row] || options[:headers] || options[:header] || false
    @mode = DSV.normalised_mode(options[:mode])
    @column_separator = options[:column_separator] || options[:col_sep] || ','
    @selected_columns = options[:selected_columns]
    @as_array = options[:as_array] || false
    if options[:columns]
      self.columns = options[:columns]
    else
      self.columns
    end
    @rows = []
  end

  def open_source(source, options)
    if source.is_a?(::String)
      DSV.source_type(source, options[:mode]).source(source, options)
    else
      source
    end
  end

  def forget_columns
    return if @columns_given || @header_read || !defined?(@columns)
    remove_instance_variable(:@columns)
    @attributes = @repeated_names = nil
  end

  def selection(selected_columns)
    column_names(selected_columns.empty? ? Array(@selected_columns) : selected_columns)
  end

  def validate_selection(selected_columns)
    unknown = selected_columns.reject{|column| column.is_a?(::Integer)} - (attributes || [])
    return if unknown.empty?
    copula = unknown.count > 1 ? 'are not columns' : 'is not a column'
    names = attributes ? "give any of #{attributes.uniq.collect(&:inspect).join(', ')}" : 'no header or columns: was given to name any'
    raise ::ArgumentError, "#{unknown.collect(&:inspect).join(', ')} #{copula}; #{names}"
  end

  def column_names(selected_columns)
    selected_columns.flatten.collect{|column| column.is_a?(::Symbol) ? column.to_s : column}
  end

  def keyed_by_name?(row)
    row.is_a?(::Hash) && (row.keys[0].is_a?(::String) || row.keys[0].is_a?(::Symbol))
  end

  def row_keys(row, names)
    (@row_keys ||= {})[names] ||= (
      if row.is_a?(::Hash) && row.keys[0].is_a?(::Symbol)
        names.collect{|name| name.is_a?(::String) ? name.to_sym : name}
      else
        names.collect{|name| name.is_a?(::Symbol) ? name.to_s : name}
      end
    )
  end

  def store_field(parsed_row, name, value)
    if repeated_names.include?(name)
      (parsed_row[name] ||= []) << value
    else
      parsed_row[name] = value
    end
  end

  def values_in_order(row, keys = attributes)
    return row.values_at(*keys) if repeated_names.empty?
    occurrence = ::Hash.new(0)
    attributes.zip(keys).collect do |name, key|
      value = row[key]
      value = value[occurrence[name]] if value.is_a?(::Array) && repeated_names.include?(name)
      occurrence[name] += 1
      value
    end
  end

  def blank?(value)
    value.nil? || value.empty?
  end

  def split_row(raw_row)
    row = raw_row.chomp(@row_separator)
    case @quote
    when :unquoted; split_on(row, @column_separator)
    when :double; split_wholly_quoted(row, '"')
    when :single; split_wholly_quoted(row, "'")
    else split_quoted(row)
    end
  end

  def split_on(row, separator)
    case separator
    when ::Regexp; pieces_and_separators(row, separator).first
    when ' '; row.split(/ /, -1)
    else row.split(separator, -1)
    end
  end

  def pieces_and_separators(row, separator)
    pieces, separators, position = [], [], 0
    row.scan(separator) do
      match = ::Regexp.last_match
      pieces << row[position...match.begin(0)]
      separators << match[0]
      position = match.end(0)
    end
    [pieces << row[position..], separators]
  end

  def split_quoted(row)
    if @column_separator.is_a?(::Regexp)
      reassemble_quoted_fields(*pieces_and_separators(row, @column_separator))
    else
      reassemble_quoted_fields(split_on(row, @column_separator))
    end
  end

  def split_wholly_quoted(row, quote_char)
    raise UnquotedField.new(@quote) unless row.start_with?(quote_char)
    fields = split_on(row.delete_prefix(quote_char), quoted_separator(quote_char))
    return reassemble_wholly_quoted_fields(row, quote_char) unless fields.last && trailing_quotes(fields.last, -1, quote_char.getbyte(0)).odd?
    fields[-1] = fields.last.delete_suffix(quote_char)
    unescaped_fields(fields, quote_char) || reassemble_wholly_quoted_fields(row, quote_char)
  end

  def reassemble_wholly_quoted_fields(row, quote_char)
    pieces, separators = (
      if @column_separator.is_a?(::Regexp)
        pieces_and_separators(row, @column_separator)
      else
        [split_on(row, @column_separator), nil]
      end
    )
    fields = []
    buffer = nil
    quote_byte, escaped = quote_char.getbyte(0), quote_char * 2
    pieces.each_with_index do |piece, i|
      if buffer && trailing_quotes(piece, -1, quote_byte).even?
        buffer << separator_before(i, separators) << piece
      elsif buffer
        fields << (buffer << separator_before(i, separators) << piece.delete_suffix(quote_char)).gsub(escaped, quote_char)
        buffer = nil
      elsif !piece.start_with?(quote_char)
        raise UnquotedField.new(@quote)
      elsif trailing_quotes(piece, 0, quote_byte).even?
        buffer = +piece.delete_prefix(quote_char)
      else
        fields << piece.delete_prefix(quote_char).delete_suffix(quote_char).gsub(escaped, quote_char)
      end
    end
    fields unless buffer
  end

  def unescaped_fields(fields, quote_char)
    escaped = quote_char * 2
    fields.collect do |field|
      next field unless field.include?(quote_char)
      unescaped = field.gsub(escaped, quote_char)
      return nil unless field.count(quote_char) == 2 * unescaped.count(quote_char)
      unescaped
    end
  end

  def quoted_separator(quote_char)
    (@quoted_separators ||= {})[quote_char] ||= (
      if @column_separator.is_a?(::Regexp)
        ::Regexp.new(quote_char + '(?:' + @column_separator.source + ')' + quote_char, @column_separator.options)
      else
        quote_char + @column_separator + quote_char
      end
    )
  end

  def reassemble_quoted_fields(pieces, separators = nil)
    fields = []
    buffer = nil
    pieces.each_with_index do |piece, i|
      if buffer && trailing_quotes(piece, -1).even?
        buffer << separator_before(i, separators) << piece
      elsif buffer
        fields << (buffer << separator_before(i, separators) << piece.delete_suffix('"')).gsub('""', '"')
        buffer = nil
      elsif piece.start_with?('"') && trailing_quotes(piece, 0).even?
        buffer = +piece.delete_prefix('"')
      elsif piece.start_with?('"')
        fields << piece.delete_prefix('"').delete_suffix('"').gsub('""', '"')
      else
        fields << piece
      end
    end
    fields unless buffer
  end

  def trailing_quotes(piece, floor, quote_byte = 34)
    i = piece.bytesize - 1
    i -= 1 while i > floor && piece.getbyte(i) == quote_byte
    piece.bytesize - 1 - i
  end

  def separator_before(i, separators)
    separators ? separators[i - 1] : @column_separator
  end

  def row_fields(raw_row)
    raw_row << @source.gets(@row_separator) until (fields = split_row(raw_row)) || @source.eof?
    fields || raise(UnterminatedQuote.new(line_of(raw_row)))
  rescue UnexpectedRow => error
    error.line = line_of(raw_row)
    raise
  end

  def line_of(raw_row)
    start = @source.pos - raw_row.bytesize
    @source.rewind
    @source.read(start).to_s.scan(@row_separator).length + 1
  end

  def parse_fields(fields, *selected_columns)
    return fields.values_at(*positions(selected_columns)) if @as_array && !selected_columns.empty?
    parsed_row = {}
    i = -1
    if selected_columns.empty?
      if blank?(@columns)
        fields.each{|column_value| parsed_row[i += 1] = column_value}
      elsif repeated_names.empty?
        fields.each{|column_value| parsed_row[attributes[i += 1]] = column_value}
      else
        fields.each{|column_value| store_field(parsed_row, attributes[i += 1], column_value)}
      end
    else
      case selected_columns[0]
      when Integer
        fields.each{|column_value| parsed_row[i] = column_value unless !selected_columns.include?(i += 1)}
      else
        if repeated_names.empty?
          fields.each{|column_value| parsed_row[attributes[i]] = column_value unless !selected_columns.include?(attributes[i += 1])}
        else
          fields.each{|column_value| store_field(parsed_row, attributes[i], column_value) unless !selected_columns.include?(attributes[i += 1])}
        end
      end
    end
    if @as_array
      if blank?(@columns)
        (0..(parsed_row.size - 1)).inject([]){|a,i| a << parsed_row[i]}
      else
        values_in_order(parsed_row)
      end
    else
      parsed_row
    end
  end

  def positions(selected_columns)
    selected_columns.flat_map{|column| column.is_a?(::Integer) ? column : Array((columns || {})[column])}.sort
  end

  def empty_source
    @source.rewind
    @source.truncate(0)
  end

  def writes_header?
    return true unless ['a', 'a+'].include?(@mode) && @source.respond_to?(:size)
    @source.size.zero?
  end

  def write_values(values)
    @render_row ||= row_renderer
    @source.write(@render_row.call(values))
  end

  def write_column_separator
    raise ::ArgumentError, "a Regexp column separator can be read with, not written with; give a String to write" if @column_separator.is_a?(::Regexp)
    @column_separator
  end

  def row_renderer
    separator = write_column_separator
    case @quote
    when :unquoted; unquoted_row_renderer(separator)
    when :single; quoted_row_renderer("'", separator)
    else quoted_row_renderer('"', separator)
    end
  end

  def quoted_row_renderer(quote_char, separator)
    doubled_quote = quote_char * 2
    ->(values){values.collect{|value| quote_char + value.to_s.gsub(quote_char, doubled_quote) + quote_char}.join(separator) + @row_separator}
  end

  def unquoted_row_renderer(separator)
    ->(values){values.join(separator) + @row_separator}
  end
end # class DSV
