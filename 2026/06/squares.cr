class Puzzle
  alias Pt = Tuple(Int16, Int16)
  @points = {} of Pt => Int16

  def initialize(fpath : String)
    File.read_lines(fpath).each_with_index { |line, y|
      line.chomp.each_char_with_index { |ch, idx|
        next if ch != '#'
        pt = Pt.new(y.to_i16, idx.to_i16)
        @points[pt] = 1
      }
    }

#   puts "Read in #{@points.size} points"
  end
end

begin
  puzzle = Puzzle.new(ARGV[0])
rescue err
  puts "#{err}"
  exit 1
end

# we need to count the number of squares formed by the points we're reading,
# without double-counting (or worse).
# For this we rely on the Crystal Hash type's property that it will enumerate
# points in the order they are added, and iterate only through potential
# top-left corner points.
pt_arr = puzzle.@points.keys
num_squares = 0

pt_arr.each_with_index { |pt, idx|
  # idx is our top left corner, the remaining points in this row form top row
  # of potentially-rotated square
  next_idx = idx + 1
  next if next_idx >= pt_arr.size

  # more points, see if there are enough for a square
  pt_arr.each(within: next_idx..) { |pt2|
    y1, x1 = pt
    y2, x2 = pt2

   #break if y2 != y1 # we've moved off the row

    # two points on top row, see if corresponding bottom row
    # exists
    dx = x2 - x1
    dy = y2 - y1
    # form what the 3rd and 4th points of a rotated square should be
    next unless puzzle.@points.fetch(Puzzle::Pt.new(y1 + dx, x1 - dy), 0) > 0
    next unless puzzle.@points.fetch(Puzzle::Pt.new(y2 + dx, x2 - dy), 0) > 0
    # NOTE: this will double-count squares in the long run because our current
    # 3rd point will be symmetrical once we loop to it as our 2nd point and
    # re-detect the same square
    num_squares += 1
  }
}

puts "#{(num_squares/2).to_i}"
