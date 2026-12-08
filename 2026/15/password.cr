class Puzzle
  @seed = ""
  @pw_start  = 0
  @pw_length = 0

  def initialize(fpath : String)
    File.read_lines(fpath).each { |line|
      key, val = line.split(/\s*:\s*/)
      if key == "Seed"
        @seed = val
      elsif key == "Password start"
        @pw_start = val.to_i
      elsif key == "Password length"
        @pw_length = val.to_i
      else
        raise "Invalid input"
      end
    }
  end
end

class Hasher
  include Iterator(String)

  def initialize(@seed : String)
    @cur = @seed
    @n   = 1
  end

  # WARNING: Never stops. Use *only* with Iterable, not Enumerable!
  def next
    # Expand out current seed string based on n
    new_piece = @cur[@n - 1, @n]
    @n += 1
    @cur = @cur + new_piece.reverse
    return @cur
  end
end

begin
  filename = ARGV.empty? ? "input" : ARGV[0]
  puzzle = Puzzle.new(filename)
  h = Hasher.new(puzzle.@seed)
  result = h
    .skip_while { |s| s.size < (puzzle.@pw_start + puzzle.@pw_length) }
    .first(1)
    .next

  if result.is_a?(String)
    puts result[puzzle.@pw_start - 1, puzzle.@pw_length]
  else
    raise "Shouldn't get here"
  end
rescue err
  puts "#{err}"
  exit 1
end
