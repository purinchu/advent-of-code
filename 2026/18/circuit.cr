@[Flags]
enum Direction
  Right
  Left
  Up
  Down
  Blocked
end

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

# A grouping of interconnected damaged-trace nodes
alias Clump = Set(Tuple(Int32,Int32))

# All remaining clumps after initial reconstruction
alias Clumps = Array(Clump)

# The state space for Djikstra search is based on the number of points entered
# into the clump, {x,y} and the actual char.  Points that don't resolve will be
# set to infinite distance.
alias ProblemState = Set(Tuple(Int32, Int32, Char))

class Puzzle
  @grid = [] of String
  @trace = [] of Array(Direction)
  @h, @w = 0, 0
  @num_obs = 0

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
      @num_obs += line.count('#')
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

  def update_grid(g : Array(Array(Char)))
    @grid = g.map { |l| l.join }.to_a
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

def find_char (g : Array(Array(Char)), ch : Char) : Tuple(Int32, Int32) | Nil
  g.each_with_index { |l, y|
    l.each_with_index { |this_char, x|
      return {x, y} if this_char == ch
    }
  }
  nil
end

def potential_nodes_at (g : Array(Array(Char)), pos : Tuple(Int32, Int32)) : Set(Char)
  # L R U D from pos
  offsets = {
    {-1, 0} => {Direction::Right, ['-', '7', 'J'] },
    { 1, 0} => {Direction::Left,  ['-', 'F', 'L'] },
    { 0,-1} => {Direction::Down,  ['|', 'J', 'L'] },
    { 0, 1} => {Direction::Up,    ['|', 'F', '7'] },
  }

  x, y = pos

  return Set(Char).new if g[y][x] != '.'

  # Assume we have an open neighbor and filter down viable candidate from
  # there.
  viable_ch = %w[| - J 7 F L].map(&.[0]).to_set

  # Now handle non-open neighbors. If we see any at all, then our cell must be
  # able to fit the non-open neighbor.
  offsets.each { |delta, neighbor_reqts|
    dx, dy = delta
    neighbor = g[y + dy][x + dx]
    next if neighbor == '.'

    back_dir, avail_nodes = neighbor_reqts
    avail_nodes_set = avail_nodes.to_set
    neighbor_dir = dir_from_ch(neighbor)

    if (neighbor_dir & back_dir) == back_dir
      viable_ch = viable_ch & avail_nodes_set
    end
  }

  # Now remove all impossible combinations that may have accumulated
  offsets.each { |delta, neighbor_reqts|
    dx, dy = delta
    neighbor = g[y + dy][x + dx]

    back_dir, avail_nodes = neighbor_reqts
    avail_nodes_set = avail_nodes.to_set
    neighbor_dir = dir_from_ch(neighbor)

    #if neighbor == '#'
    #  viable_ch = viable_ch - avail_nodes_set # can't flow into an obstruction
    #elsif neighbor != '.'
    if neighbor != '.'
      unviable = Set(Char).new
      # Only connections where we can point to them and they can point to us
      # are workable

      viable_ch.each { |node_opt|
        node_dirs = dir_from_ch(node_opt)
        # ensure every direction we'd connect is reachable in reverse. Only do
        # this for the offsets pass we're we are considering that neighbor
        if node_dirs.left?     && dx == -1 && !neighbor_dir.right?
          unviable << node_opt
        elsif node_dirs.right? && dx ==  1 && !neighbor_dir.left?
          unviable << node_opt
        elsif node_dirs.up?    && dy == -1 && !neighbor_dir.down?
          unviable << node_opt
        elsif node_dirs.down?  && dy ==  1 && !neighbor_dir.up?
          unviable << node_opt
        end
      }

      viable_ch = viable_ch - unviable
    end
  }

  return viable_ch
end

# Returns the position of the next cell to transit to along with the direction
# of travel. last_dir should be nil for the first call, and otherwise should be
# the direction we traveled *to* get here.  E.g. if we call [1] -> [2] for the
# next dir in cell [2], we'd pass Direction::Right, not Left
def next_cell(g : Array(Array(Char)), pt : Tuple(Int32, Int32), last_dir : Direction) : Tuple(Tuple(Int32, Int32), Direction) | Nil
  x, y = pt
  dir = dir_from_ch(g[y][x])

  # Stop path traversal if we run into a partial chunk not yet filled
  if dir.none?
    return nil
  end

  # Remove path to the cell we came from
  dir = dir & ~(case last_dir
  when Direction::Left  then Direction::Right
  when Direction::Right then Direction::Left
  when Direction::Up    then Direction::Down
  when Direction::Down  then Direction::Up
  else raise "Unhandled"
  end)

  raise "Error with dir" if dir.to_i.popcount != 1

  # Now grab the next cell
  ch = case dir
  when Direction::Left  then x = x - 1
  when Direction::Right then x = x + 1
  when Direction::Up    then y = y - 1
  when Direction::Down  then y = y + 1
  else raise "Unhandled"
  end

  { {x, y}, dir}
end

def trace_loop_length (g : Array(Array(Char)), max_size : Int32, start : Tuple(Int32, Int32) | Nil = nil) : Int32 | Nil
  i = 1
  start = {1, 1} if start.nil?
  init_ch = g[start[1]][start[0]]
  next_dir = case init_ch
  when 'F' then Direction::Up
  when '7' then Direction::Up
  when 'J' then Direction::Down
  when 'L' then Direction::Down
  when '|' then Direction::Up
  when '-' then Direction::Right
  else raise "Improper start pos"
  end

  tpl = next_cell(g, start, next_dir)
  return nil if tpl.nil?
  next_pos, next_dir = tpl

  while next_pos != start && i < max_size
    i += 1
    tpl = next_cell(g, next_pos, next_dir)
    return nil if tpl.nil?
    next_pos, next_dir = tpl
  end

  i
end

# Checks the given pt and its four surrounding points to see if they are
# logically compatible as-is by checking directions
def pt_ok_at(g : Array(Array(Char)), pt : Tuple(Int32, Int32)) : Bool
  x, y = pt
  our_dir = dir_from_ch(g[y][x])

  # Go in the four directions and see if we can each reach the other
  # both directions must agree on reachability or unreachability of the other

  r_neighbor_dir = dir_from_ch(g[y][x + 1]) # neighbor right
  l_neighbor_dir = dir_from_ch(g[y][x - 1]) # neighbor left
  d_neighbor_dir = dir_from_ch(g[y + 1][x]) # neighbor down
  u_neighbor_dir = dir_from_ch(g[y - 1][x]) # neighbor up

  r_neighbor = g[y][x + 1] # neighbor right
  l_neighbor = g[y][x - 1] # neighbor left
  d_neighbor = g[y + 1][x] # neighbor down
  u_neighbor = g[y - 1][x] # neighbor up

  all_ok = ((r_neighbor_dir.none? || !(r_neighbor_dir.left?  ^ our_dir.right?)) &&
            (l_neighbor_dir.none? || !(l_neighbor_dir.right? ^ our_dir.left?))  &&
            (d_neighbor_dir.none? || !(d_neighbor_dir.up?    ^ our_dir.down?))  &&
            (u_neighbor_dir.none? || !(u_neighbor_dir.down?  ^ our_dir.up?)))

  if false
    puts "Looking at .#{u_neighbor}.  (#{x},#{y})"
    puts "           #{l_neighbor}#{g[y][x]}#{r_neighbor}"
    puts "           .#{d_neighbor}."

    puts "r #{!(r_neighbor_dir.left?  ^ our_dir.right?)}"
    puts "l #{!(l_neighbor_dir.right? ^ our_dir.left?)}"
    puts "d #{!(d_neighbor_dir.up?    ^ our_dir.down?)}"
    puts "u #{!(u_neighbor_dir.down?  ^ our_dir.up?)}"
    puts "   -> ok? #{all_ok}"
  end
  all_ok
end

def apply_pts(g : Array(Array(Char)), my_pts : Array(Tuple(Int32, Int32,Char))) : Bool
  my_pts.each { |pt|
    x, y, ch = pt
    g[y][x] = ch
  }

  error = my_pts.each.map { |pt|
    x, y = pt
    pt_ok_at(g, {x, y})
  }.select { |ok| !ok }
    .first

  error.nil?
end

def generate_new_clump_solution(
  g : Array(Array(Char)),
  clump : Clump,
  queue : Array(Tuple(ProblemState,Tuple(Int32, Int32, Char)))
) : ProblemState | Nil
  while !queue.empty?
    pvisited, ptch = queue.shift
    x, y, cur_ch = ptch

    # reset the grid state
    clump.each    { |x, y|     g[y][x] = '.' }
    pvisited.each { |x, y, ch| g[y][x] = ch }

    # all nodes should be OK by construction, at this point. So don't recheck
    g[y][x] = cur_ch
    #puts "Searching #{ptch}"

    # Mark this state as visited and a successor of the prior state
    pvisited = pvisited | [ptch].to_set

    # allow us to check which empty cell in this clump have been visited in
    # this search space by ignoring the precise character used
    fake_visited = pvisited.map { |x, y, ch| {x, y} }.to_set

    remainder = clump - fake_visited
    if remainder.empty? # did we find valid solutions for all nodes?
      #puts "Found a path to fill in the clump!"
      return pvisited
    else
      # Pick a cell from the remainder to search directly, as opposed to
      # picking only a neighboring cell. We already know a cell in remainder
      # is contiguous and in theory could be accessed.
      first, potentials = remainder
        .map { |pos| {pos, potential_nodes_at(g, pos)} }
        .to_a
        .sort_by { |_, pot_arr| pot_arr.size }
        .first

      potentials.each { |node_ch|
        new_pt = {first[0], first[1], node_ch}
        queue << {pvisited, new_pt}
      }
    end

    queue.sort_by! { |pvisit, _| -pvisit.size }
  end

  nil
end

begin
  filename = ARGV.empty? ? "input" : ARGV[0]
  puzzle = Puzzle.new(filename)

  made_repairs = puzzle.repair_obvious_traces
  while made_repairs
    made_repairs = puzzle.repair_obvious_traces
  end

  # Print partial grid
  puzzle.@grid.each { |l|
    puts l
  }

  # We have now to find out how to identify all "clumps" of connected nodes
  # with damaged traces. Each such set will be filtered down to candidate
  # solutions for that specific clump. Then we can iterate over the possible
  # clump combos and hopefully find the one solution that is a connected loop.
  copy = puzzle.@grid.map { |l| l.chars }.to_a
  clumps = Clumps.new
  offsets = [{-1,0},{1,0},{0,-1},{0,1}]

  loc = find_char(copy, '.')
  while !loc.nil?
    x, y = loc
    puts "Searching for clump connected to #{x},#{y}"

    clump = Clump.new
    queue = [] of Tuple(Int32,Int32)
    queue << loc
    while !queue.empty?
      node = queue.shift
      clump << node

      unmet_friends = offsets.map { |dx, dy| {node[0] + dx, node[1] + dy} }
        .select { |nx, ny| copy[ny][nx] == '.' }
        .to_set - clump
      queue.concat(unmet_friends)
    end

    puts "Found a clump of connected nodes: #{clump}"
    clumps << clump

    # Temporarily fill in clump so we don't find it again
    clump.each { |x, y|
      copy[y][x] = '#'
    }
    loc = find_char(copy, '.')
  end

  puts "Found #{clumps.size} total clumps to sort through"

  # Save prospective solutions for each clump we have, indexed by clump ID
  clump_solutions = Array(Set(ProblemState)).new(clumps.size) {
    Set(ProblemState).new
  }

  # Likewise, save a BFS queue for every clump so we can resume if we need more
  # candidates
  clump_queues = Array(Array(Tuple(ProblemState,Tuple(Int32, Int32, Char)))).new(clumps.size) {
    [] of Tuple(ProblemState,Tuple(Int32, Int32, Char))
  }

  # Now for each clump, find out what possible combinations can be made
  # at each node based on its neighbors.
  clumps.each_with_index { |clump, idx|
    clump.each { |x, y|
      copy[y][x] = '.' # reset to being an open node
    }

    # the Set in the queue records prior states seen. The inner tuple records
    # the state to be visited next.
    queue   = [] of Tuple(ProblemState,Tuple(Int32, Int32, Char))

    pt = clump.each.first

    # Need to add all possible starting conditions for first cell. They will
    # be added as neighbors in the rest of the loop.
    potential_nodes_at(copy, {pt[0], pt[1]}).each { |ch|
      init_state = ProblemState.new
      queue << {init_state, {pt[0], pt[1], ch}}
    }

    # init the queue
    clump_queues[idx] = queue
  }

  # Now create the first few solutions for each
  clumps.each_with_index { |clump, idx|
    while !clump_queues[idx].empty?
      res = generate_new_clump_solution(copy, clump, clump_queues[idx])
      break if res.nil?
      clump_solutions[idx].add(res)
    end
  }

  puts "Done??"

  num_cells = puzzle.@h * puzzle.@w - puzzle.@num_obs

  clump_solutions.each_with_index { |sol, idx|
    puts "Clump #{idx + 1} solution set size: #{sol.size}"

    to_delete = sol.to_set.clear

    sol.each { |ps|
      copy2 = puzzle.@grid.map { |l| l.chars }.to_a
      ps.each { |x, y, ch| copy2[y][x] = ch }

      # check if we form a partial loop now and, if so, abort early as it
      # won't get better from here.
      init_pos = ps.each.map { |x, y, _| {x, y} }.first
      i = trace_loop_length(copy2, num_cells, init_pos)
      if !i.nil? && i < num_cells
        to_delete.add(ps)
      end
    }

    puts "Deleted #{to_delete.size} solutions" unless to_delete.empty?
    old_size = sol.size
    sol.reject! { |ps| to_delete.includes?(ps) }
    raise "size didn't change" unless sol.size == old_size - to_delete.size
  }

  # pre-bake solution sets where only 1 clump will work
  puts "Number of clump sets before: #{clump_solutions.size}"
  clump_solutions.select { |sol| sol.size == 1 }
    .each { |sol|
      copy2 = puzzle.@grid.map { |l| l.chars }.to_a
      sol.each { |ps| ps.each { |x, y, ch| copy2[y][x] = ch } }
      puzzle.update_grid(copy2)
    }
  clump_solutions.reject! { |sol| sol.size == 1 }
  puts "Number of clump sets after : #{clump_solutions.size}"

  # For the large input it is imperative to get rid of as many impossible
  # inputs as possible, so first go through the list of all solutions and see
  # which one lead to immediate too-small closed loops

  # See about trying various solution combinations
  sol_arrays = clump_solutions.map { |sol| sol.to_a }.to_a
  sol_arrays.sort_by! { |sol| sol.size }
  sol_arrays.first(5).each { |sol|
    puts "New clump solution set size: #{sol.size}"
  }
  Indexable.each_cartesian(sol_arrays) { |sol_sets|
    #copy2 = copy.map(&.dup) # reset the grid
    copy2 = puzzle.@grid.map { |l| l.chars }.to_a
    #puts "Sol set #{sol_sets}"
    aborted = false
    sol_sets.each { |ps|
      ps.each { |x, y, ch| copy2[y][x] = ch }

      # check if we form a partial loop now and, if so, abort early as it
      # won't get better from here.
      init_pos = ps.each.map { |x, y, _| {x, y} }.first
      i = trace_loop_length(copy2, num_cells, init_pos)
      if !i.nil? && i < num_cells
        #puts "Aborting after closed loop detected smaller than allowed"
        aborted = true
        break
      end
    }
    #puts "Applied solution set #{sol_sets}, tracing..."

    next if aborted

    i = trace_loop_length(copy2, num_cells)
    next if i.nil?
    #puts "Traced over #{i} steps (expected #{num_cells}). next_pos=#{next_pos}"
    if num_cells == i
      puts "Found a solution!"
      copy2.each { |l| puts l.join }
      puzzle.update_grid(copy2)
      #puzzle.@grid = copy2.map { |l| l.join }.to_a
      cost = puzzle.calculate_print_cost
      puts "Cost is #{cost}"
      break
    end
  }

# copy2 = copy.dup
# clump_solutions.each { |sol|
#   sol.each { |ps|
#     ps.each { |x, y, ch|
#       copy2[y][x] = ch
#     }
#   }
# }
# copy2.each { |l|
#   puts l.join
# }

# # Let's trace from 1,1 and count
# i = 1
# next_pos, next_dir = next_cell(copy2, {1, 1}, Direction::Up)
# while next_pos != {1, 1} && i < puzzle.@h * puzzle.@w
#   i += 1
#   next_pos, next_dir = next_cell(copy2, next_pos, next_dir)
# end

# num_cells = puzzle.@h * puzzle.@w
# puts "Traced over #{i} steps (expected #{num_cells}). next_pos=#{next_pos}"

  #sum = puzzle.calculate_print_cost
  #puts "Total cost #{sum}"
rescue err
  puts "#{err}"
  exit 1
end
