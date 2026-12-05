class Puzzle
  @barcodes = [] of String
  @barcode = ""

  def initialize(fpath : String)
    @barcodes = File.read_lines(fpath)
    puts "Read in #{@barcodes.size} barcodes"
    @barcode = @barcodes.join
  end
end

# returns the set of characters in the given string, every step chars, starting at offset
def subset_by_step(str : String, step : Int32, offset : Int32) : Set(Char)
  return Set(Char).new if step >= str.size
  chars = str.chars.each_step(step, offset: offset).to_set
  return chars
end

def analyze_for_n(templ : String, n : Int32) : Bool
  # check all letters off at time to look for conflicts if none have conflicts
  # over the whole string, the length is valid at the given offset
  if n < 1
    raise "wrong n"
  end

  0.upto(n - 1) { |off|
    chars = subset_by_step(templ, n, off)
    chars.delete('?') # wildcards cannot cause conflicts for this
    return false if chars.size > 1 # oops, misaligned at this offset
  }

  return true # every offset worked for this n
end

begin
  puzzle = Puzzle.new(ARGV[0])

  #puts "Barcode: #{puzzle.@barcode}"

  1.upto(puzzle.@barcode.size) { |size|
    res = analyze_for_n(puzzle.@barcode, size)
    if res
      puts "#{size}"
      exit 0
    end
  }
rescue err
  puts "#{err}"
  exit 1
end

