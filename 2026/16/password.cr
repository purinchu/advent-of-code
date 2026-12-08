class Puzzle
  @seed = ""
  @pw_start  = 0i64
  @pw_length = 0i64
  @char_storage = {} of Int64 => Char
  @cache_hit = 0i64
  @cache_att = 0i64

  def initialize(fpath : String)
    File.read_lines(fpath).each { |line|
      key, val = line.split(/\s*:\s*/)
      case key
      when "Seed"
        @seed = val
      when "Password start"
        @pw_start = val.to_i64
      when "Password length"
        @pw_length = val.to_i64
      else
        raise "Invalid input"
      end
    }

    @pw_start += 100000000000000i64
  end

  # Find the "step n" that would have resulted in char at this pos
  # being set, accounting for seed length. pos is 1-indexed
  def n_for_char_pos(pos : Int64)
    return 0 if pos <= @seed.size
    excess : Int64 = pos - @seed.size.to_i64
    res : Int64 = ((-1i64 + Math.sqrt(1i64 + 8i64 * excess)) / 2).ceil.to_i64
    return res
  end

  def char_at(pos : Int64)
    return @seed[pos - 1] if pos <= @seed.size

    @cache_att += 1
    if @char_storage.has_key?(pos)
      @cache_hit += 1
      return @char_storage[pos]
    end

    n = n_for_char_pos(pos)
    raise "huh" if n < 1

    # came from a previous seed expansion, trace it down
    last_pos_prev_step = ((n * (n - 1)) >> 1) + @seed.size
    desired_char_index = (n - 1).to_i64 + n - (pos - last_pos_prev_step)
    out_char = char_at(desired_char_index + 1)

    @char_storage[pos] = out_char
    out_char
  end
end

begin
  filename = ARGV.empty? ? "input" : ARGV[0]
  puzzle = Puzzle.new(filename)

  str = ""
  puzzle.@pw_start.to(puzzle.@pw_start + puzzle.@pw_length - 1i64) { |n|
    ch = puzzle.char_at(n)
    str += ch
  }
  puts "str: #{str}"
  cache_rate = puzzle.@cache_hit * 100i64 / puzzle.@cache_att
  puts "Cache hit rate: #{cache_rate}"
rescue err
  puts "#{err}"
  exit 1
end
