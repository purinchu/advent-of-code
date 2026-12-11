alias Pos = Tuple(Int16, Int16)
record Region, grid : Array(Array(Char)), goals : Array(Pos), starts : Array(Pos)

class Puzzle
  @regions = [] of Region
  @intersects = [] of Array(Pos) # intersections for each region by region idx
  @offsets : StaticArray(Tuple(Int16,Int16),4)

  def initialize(fpath : String)
    @offsets = StaticArray(Tuple(Int16,Int16),4).new { |i|
      p = [{-1,0},{1,0},{0,-1},{0,1}][i]
      { p[0].to_i16, p[1].to_i16 }
    }

    text = File.read(fpath)
    text.split("\n\n").each { |reg|
      g = reg.split("\n").map(&.chars).to_a
      mg = [] of Pos
      ms = [] of Pos

      g.each_with_index { |l, y|
        l.each_with_index { |ch, x|
          p : Pos = {x.to_i16,y.to_i16}
          ms.push(p) if ch == '@';
          mg.push(p) if ch == 'S';
        }
      }

      # remove visible icon to avoid interference in later search algo
      ms.each { |x, y| g[y][x] = '.' }

      @regions.push (Region.new(g, mg, ms))
    }
  end

  # return true if the robots in broadcast mode would consider the given
  # configuration an intersections (i.e. they could choose to make progress in
  # more than 2 directions)
  def is_intersection(r_idx : Int32, pos : Array(Pos), from : Tuple(Int16,Int16)) : Bool
    # for the 3 open directions, return a 1 for each robot if the path is open
    # (the 4th direction is the dx/dy that brough us here, so we ignore that
    # for consideration of intersectionness, which is why we check for 2 open
    # paths
    from_x, from_y = from
    num_open_paths = @offsets.map { |dx, dy|
      next if dx == -from_x && dy == -from_y
      pos_dirs_open = [] of Bool
      pos.each { |x, y|
        ch = @regions[r_idx].grid[dy+y][dx+x]
        pos_dirs_open << (ch == '.' || ch == 'S' || ch == '@')
      }
      # if at least one robot can move this direction, this direction is open
      pos_dirs_open.reduce { |a, b| a || b }
    }.count(true)

    return num_open_paths >= 2
  end

  def solve_region(idx : Int32) : Int16 | Nil
    r = @regions[idx]

    # this problem is a bit different in that the problem state involves
    # an array of current positions, not just a single position.
    visited = Set(Array(Pos)).new
    #preds   = {} of Array(Pos) => Array(Pos)
    queue = [] of Array(Pos)
    dist = Hash(Array(Pos),Int16).new { |hash, key| hash[key] = Int16::MAX }

    queue << r.starts
    num_queued = 0i64
    dist[r.starts] = 0 # reset init distance since it defaults to max

    while !queue.empty?
      cur = queue.shift
      if cur == r.goals
        # done
        puts "Found path of distance #{dist[cur]} after #{num_queued} queued nodes"
        return dist[cur]
      end

      #raise "already visited" unless visited.add?(cur)
      next unless visited.add?(cur)
      new_dist = dist[cur] + 1

     #copy = r.grid.map { |l| l.dup }.to_a
     #cur.each { |x, y| copy[y][x] = '@' }
     #copy.each { |l| puts l.join }
     #puts "--- (dist #{dist[cur]}"

      # find unvisited neighbors
      @offsets.each { |dx, dy|
        last_pos = cur
        blocked = false
        new_dist = dist[cur] + 1
        next_pos = cur.map { |rx, ry|
          nx, ny = rx + dx, ry + dy

          nch = r.grid[ny][nx]
          if nch == '.' || nch == 'S'
            # can move this robot, do so
            {nx, ny}
          else
            blocked = true
            {rx, ry}
          end
        }.to_a

        next if visited === next_pos # also checks for next_pos == cur_pos
        next if dist[next_pos] < new_dist

        # see how far we can go before an intersection, to reduce the search
        # space
        intersected = blocked || is_intersection(idx, next_pos, {dx, dy})
        #intersected = true

        while !intersected && !blocked
          #puts "Not in an intersection, keep going #{next_pos}/#{new_dist}"
          last_pos = next_pos
          blocked = false
          next_pos = next_pos.map { |rx, ry|
            nx, ny = rx + dx, ry + dy

            nch = r.grid[ny][nx]
            if nch == '.' || nch == 'S'
              # can move this robot, do so
              {nx, ny}
            else
              blocked = true
              {rx, ry}
            end
          }.to_a

          # don't update distance if we got stuck, just stop here and make
          # a node to visit.
          break if last_pos == next_pos

          new_dist += 1
          intersected = is_intersection(idx, next_pos, {dx, dy})
        end

        next if visited === next_pos

        ndist = dist[next_pos]
        if new_dist < ndist
          dist[next_pos] = new_dist
          num_queued += 1
          #preds[next_pos] = cur
          queue << next_pos
        end
      }

      heur = ->(arr : Array(Pos)) {
        # try to estimate remaining cost to the goal from this node. We'll
        # start with Manhattan Distance
        costs = [] of Int16
        cost = arr.each_with_index { |pos, idx|
          x, y = pos
          goal = r.goals[idx]
          md = {(x-goal[0]).abs,(y-goal[1]).abs}
          costs << md[0] + md[1]
        }
        costs.max
      }

      queue.unstable_sort_by! { |n| dist[n] + heur.call(n) }
    end

    nil
  end

end

begin
  puzzle = Puzzle.new(ARGV.first? || "input")

  prod = 1i64
  puzzle.@regions.each_with_index { |reg, idx|
    #puts "Region #{idx+1}:"
    #reg.grid.map { |l| puts l.join }
    #puts "Start (x#{reg.starts.size}): #{reg.starts}"
    #puts "Goal  (x#{ reg.goals.size}): #{reg.goals}"
    #puts "---\n"
    res = puzzle.solve_region(idx)
    raise "no solution" if res.nil?
    prod *= res
  }
  puts "#{prod}"
rescue err
  puts "#{err}"
  exit 1
end
