@[Flags]
enum Direction
  Right
  Left
  Up
  Down
  Blocked
end

class Puzzle
  @grid = [] of String
  @trace = [] of Array(Direction)
  @h, @w = 0, 0

  def dir_from_ch(ch : Char) : Direction
    case ch
    when '|' then (Direction::Up    | Direction::Down)
    when '-' then (Direction::Left  | Direction::Right)
    when 'F' then (Direction::Right | Direction::Down)
    when '7' then (Direction::Left  | Direction::Down)
    when 'L' then (Direction::Right | Direction::Up)
    when 'J' then (Direction::Left  | Direction::Up)
    when '#' then  Direction::Blocked
    when '.' then  Direction::None
    else
      raise "bad char #{ch}"
    end
  end

  def initialize(fpath : String)
    pad_line = ""
    t_line = [] of Direction
    h, w = 0, 0

    File.read_lines(fpath).each { |line|
      # pad the line so that we can always do neighbor checks
      # w/out bounds checks
      if @grid.empty?
        h, w = line.size, line.size
        pad_line = "#" * (line.size + 2)
        @grid << pad_line

        t_line = pad_line.each_char.map { |ch| dir_from_ch(ch) }.to_a
        @trace << t_line
      end

      adj_line = "#" + line + "#"
      @grid << adj_line
      @trace << adj_line.each_char.map { |ch| dir_from_ch(ch) }.to_a
    }

    # final line
    @grid << pad_line
    @trace << t_line
    @h, @w = h, w
  end

  def neighbor_traces (x : Int32, y : Int32) : Array(Direction)
    offsets = [{-1,0},{1,0},{0,-1},{0,1}]
    neighbors = offsets.map { |dx, dy| @trace[y+dy][x+dx] }
    return neighbors
  end

  def is_trace_path_open(dest : Direction, from : Direction) : Bool
    return false if dest.blocked?
    return true  if dest.none?

    case from
    when Direction::Up    then dest.down?
    when Direction::Down  then dest.up?
    when Direction::Left  then dest.right?
    when Direction::Right then dest.left?
    else
      raise "Invalid from direction #{from}"
    end
  end

  def reachable_neighbors (ns : Array(Direction)) : Array(Bool)
    # Neighbors line up like Left, Right, Up, Down. See if each is reachable.
    #from_dirs = [Direction::Right, Direction::Left, Direction::Down, Direction::Up]
    from_dirs = [Direction::Left, Direction::Right, Direction::Up, Direction::Down]
    return ns.zip(from_dirs).map { |n, f| is_trace_path_open(n,f) ? true : false }.to_a
  end

  # returns the kind of character that can be connected to the given four
  # neighbors as returned by neighbor_traces
  def viable_connector_to (ns : Array(Direction)) : Char
    raise "Wrong neighbors" if ns.size != 4

    # Neighbors line up like Left, Right, Up, Down. See if each is reachable.
    is_reachable = reachable_neighbors(ns)

    # If there's exactly 2 neighbors we can join, do so
    if is_reachable.count(true) == 2
      reached = is_reachable.map { |ok| ok ? 1 : 0 }.join
      res = case reached
      when "1100" then '-'
      when "1010" then 'J'
      when "1001" then '7'
      when "0110" then 'L'
      when "0101" then 'F'
      when "0011" then '|'
      else
        raise "oops"
      end
      return res
    end

    return '#'
  end

  def repair_obvious_traces
    repair_list = [] of Tuple(Int32, Int32, Char)

    1.upto(@h) { |y|
      1.upto(@w) { |x|
        t = @trace[y][x]
        next unless t == Direction::None # can't fix traces already set

        nt = neighbor_traces(x, y)
        reached = reachable_neighbors(nt)
        # Need to check for blockages first. Just having two open neighbors
        # isn't enough to guarantee a trace will work here.
        if reached.count(true) == 2
          repl = viable_connector_to(nt)
         #puts "cell #{@grid[y][x]} at #{x},#{y} blocked on exactly 2 ends, can be filled in with #{repl}"
          repair_list << {x, y, repl}
        else
          # do we have exactly two reachable neighbors that are themselves
          # traces and not "open"? If so, we can connect them. Find out by
          # pretending open neighbors are instead blocked.
          nt = nt.map { |n| n == Direction::None ? Direction::Blocked : n }
          reached = reachable_neighbors(nt)
          if reached.count(true) == 2
            repl = viable_connector_to(nt)
           #puts "cell #{@grid[y][x]} at #{x},#{y} can connect exactly 2 peers, can be filled in with #{repl}"
            repair_list << {x, y, repl}
          end
        end
      }
    }

    repair_list.each { |x, y, repl|
      @grid[y] = @grid[y].sub(x, repl)
      @trace[y][x] = dir_from_ch(repl)
    }

    return !repair_list.empty?
  end

  def calculate_print_cost
    sum = 0i64
    @grid.each_with_index { |l, y|
      l.chars.each_with_index { |ch, x|
        pos_factor = 1 + 1000i64 * (x - 1) + (y - 1)
        base_factor = case ch
          when '|' then 2i64
          when '-' then 3i64
          when 'F' then 5i64
          when '7' then 7i64
          when 'L' then 11i64
          when 'J' then 13i64
          else 0i64
        end

        sum += (pos_factor * base_factor)
      }
    }
    sum
  end
end

begin
  filename = ARGV.empty? ? "input" : ARGV[0]
  puzzle = Puzzle.new(filename)

  made_repairs = puzzle.repair_obvious_traces
  while made_repairs
    made_repairs = puzzle.repair_obvious_traces
  end

  # Print final grid
  puzzle.@grid.each { |l|
    puts l
  }

  sum = puzzle.calculate_print_cost
  puts "Total cost #{sum}"
rescue err
  puts "#{err}"
  exit 1
end
