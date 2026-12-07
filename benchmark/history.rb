# benchmark/history.rb

require 'stringio'
require_relative 'samples'

RUNS = 10
DATA_2011 = '2f07308:SimpleCSV.rbd/test/new/test_data.csv'

def usage
  puts "Usage: ruby benchmark/history.rb LIBRARY [FILES_DIRECTORY]"
  puts
  puts "Times reading by LIBRARY with its defaults, as the best of #{RUNS} runs, with the objects made a row."
  puts "LIBRARY is csv, for stdlib CSV; a csv.rb or faster_csv.rb, for an earlier stdlib CSV or FasterCSV; or the dsv.rb or SimpleCSV.rb of any version of this library."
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
  when 'csv.rb', 'faster_csv.rb'; load File.expand_path(library)
  else
    $LOAD_PATH.unshift(File.dirname(File.expand_path(library)))
    require File.expand_path(library)
  end
end

def label
  @label ||= (
    case File.basename(library)
    when 'csv', 'csv.rb'; "csv #{CSV::VERSION}"
    when 'faster_csv.rb'; "fastercsv #{FasterCSV::VERSION}"
    when 'dsv.rb'; "dsv #{DSV::VERSION if defined?(DSV::VERSION)}"
    else
      "#{File.basename(library, '.rb').downcase} #{File.read(library)[/^# (\d+\.\d+\.\d+)/, 1]}"
    end
  )
end

def read(text)
  case File.basename(library)
  when 'csv', 'csv.rb'; CSV.parse(text)
  when 'faster_csv.rb'; FasterCSV.parse(text)
  else (defined?(DSV) ? DSV : SimpleCSV).new(StringIO.new(text)).read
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
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    copies.each{|text| read(text)}
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  end.min
end

def objects_a_row(texts)
  copies = texts.map(&:dup)
  GC.start
  before = GC.stat(:total_allocated_objects)
  copies.each{|text| read(text)}
  (GC.stat(:total_allocated_objects) - before).to_f / texts.sum{|text| text.count("\n")}
end

def main
  validate_args
  load_reader
  cases.each do |name, texts|
    puts "%-16s %-30s %6.3f s  %5.1f objects a row" % [label, name, best_time(texts), objects_a_row(texts)]
  end
end

main
