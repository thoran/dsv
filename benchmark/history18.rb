# benchmark/history18.rb

require 'stringio'
require File.expand_path('samples', File.dirname(__FILE__))

RUNS = 10
DATA_2011 = '2f07308:SimpleCSV.rbd/test/new/test_data.csv'

def usage
  puts "Usage: ruby benchmark/history18.rb LIBRARY [FILES_DIRECTORY]"
  puts
  puts "history.rb for Ruby 1.8: times reading by LIBRARY with its defaults, as the best of #{RUNS} runs."
  puts "LIBRARY is csv, for Ruby 1.8's own CSV; FasterCSV's faster_csv.rb; or the SimpleCSV.rb of a version of this library which runs on Ruby 1.8."
  puts "Each of the files in FILES_DIRECTORY is read too, beside the samples and the test data of 0.9.9."
end

def validate_args
  return if (1..2).include?(ARGV.length)
  usage
  exit 1
end

def library
  ARGV[0]
end

def load_reader
  $VERBOSE = nil
  case File.basename(library)
  when 'csv'; require 'csv'
  when 'faster_csv.rb'; load File.expand_path(library)
  else
    $LOAD_PATH.unshift(File.dirname(File.expand_path(library)))
    require File.expand_path(library)
  end
end

def label
  @label ||= (
    case File.basename(library)
    when 'csv'; "csv #{RUBY_VERSION}"
    when 'faster_csv.rb'; "fastercsv #{FasterCSV::VERSION}"
    else
      "#{File.basename(library, '.rb').downcase} #{File.read(library)[/^# (\d+\.\d+\.\d+)/, 1]}"
    end
  )
end

def read(text)
  case File.basename(library)
  when 'csv'; CSV.parse(text)
  when 'faster_csv.rb'; FasterCSV.parse(text)
  else SimpleCSV.new(StringIO.new(text)).read
  end
end

def cases
  cases = [['the 2011 test data, 50 times', [`git show #{DATA_2011}` * 50]]]
  cases << ['the files', Dir[File.join(ARGV[1], '*')].sort.map{|path| File.read(path)}] unless ARGV[1].nil?
  cases + [:quoted, :mixed, :plain].map{|kind| [kind.to_s, [Samples.text(kind)]]}
end

def best_time(texts)
  RUNS.times.map do
    copies = texts.map(&:dup)
    start = Time.now
    copies.each{|text| read(text)}
    Time.now - start
  end.min
end

def main
  validate_args
  load_reader
  cases.each do |name, texts|
    puts "%-16s %-30s %6.3f s" % [label, name, best_time(texts)]
    $stdout.flush
  end
end

main
