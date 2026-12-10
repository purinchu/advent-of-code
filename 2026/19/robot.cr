alias Pos = Tuple(Int32, Int32)
record Region, grid : Array(Array(Char)), goals : Array(Pos), starts : Array(Pos)

class Puzzle
  @regions = [] of Region

  def initialize(fpath : String)
    text = File.read(fpath)
    text.split("\n\n").each { |reg|
      g = reg.split("\n").map(&.chars).to_a
      mg = [] of Pos
      ms = [] of Pos

      g.each_with_index { |l, y|
        l.each_with_index { |ch, x|
          ms.push({x,y}) if ch == '@';
          mg.push({x,y}) if ch == 'S';
        }
      }

      @regions.push (Region.new(g, mg, ms))
    }
  end

  def solve_region(idx : Int32, start_idx : Int32) : Int32 | Nil
    r = @regions[idx]
    s = r.starts[start_idx]

    visited = Set(Pos).new
    goal_set = r.goals.to_set
    queue = [] of Pos
    dist = Hash(Pos,Int32).new { |hash, key| hash[key] = Int32::MAX }

    queue << s
    dist[s] = 0 # reset init distance since it defaults to max

    while !queue.empty?
      cur = queue.shift
      if goal_set === cur
        # done
        return dist[cur]
      end

      visited << cur
      cur_dist = dist[cur]
      new_dist = cur_dist + 1
      x, y = cur

      # find unvisited neighbors
      [{-1,0},{1,0},{0,-1},{0,1}].each { |dx, dy|
        nx, ny = x + dx, y + dy

        npos = {nx, ny}
        next if visited === npos

        nch = r.grid[ny][nx]
        next unless (nch == '.' || nch == 'S')

        ndist = dist[npos]
        if new_dist < ndist
          dist[npos] = new_dist
          queue << npos
        end
      }

      queue.sort_by! { |n| dist[n] }
    end
  end

  nil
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
    sum = 0i64
    reg.starts.each_with_index { |s, sidx|
      res = puzzle.solve_region(idx, sidx)
      raise "no solution" if res.nil?
      sum += res
    }
    prod *= sum
  }
  puts "#{prod}"
rescue err
  puts "#{err}"
  exit 1
end
