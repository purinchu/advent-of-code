class Puzzle
  @seed = ""
  @pw_start  = 0i64
  @pw_length = 0i64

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

    # the string length after the seed is a pure triangular number
    excess = pos - @seed.size.to_i64

    # quadratic formula from idx = n * (n + 1) / 2 to recover the original n
    return ((-1i64 + Math.sqrt(1i64 + 8i64 * excess)) / 2).ceil.to_i64
  end

  # Find the character at the given position using the password seeding
  # rules. pos is 1-indexed. Recursive function
  def char_at(pos : Int64)
    # base case
    return @seed[pos - 1] if pos <= @seed.size

    # the char at this pos came from a step "n" seed call, back-calc the n
    n = n_for_char_pos(pos)

    # count difference between position we want and n-1's last pos to figure
    # out how to reverse the substring we'll use
    last_pos_prev_step = ((n * (n - 1)) >> 1) + @seed.size

    # for step "n" we wanted substr of length "n" starting at position "n"
    # so find position of char in that reversed substring, which is also the
    # char we want at this position. The larger our position, the smaller our
    # desired offset into the substring.
    # -------------------\/ pos--[--------\/ offset ------------]
    desired_char_pos = n.to_i64 + n - (pos - last_pos_prev_step)

    # recursive call
    char_at(desired_char_pos)
  end
end

begin
  filename = ARGV.empty? ? "input" : ARGV[0]
  puzzle = Puzzle.new(filename)

  puts puzzle.@pw_start.to(puzzle.@pw_start + puzzle.@pw_length - 1i64)
    .map { |n| puzzle.char_at(n) }
    .join
rescue err
  puts "#{err}"
  exit 1
end
