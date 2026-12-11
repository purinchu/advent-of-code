# Day 10 Part 2 (Broadcast Mode) - Exact A* with Bucket Queue, Bit-Packed States,
# Tree Per-Direction Lower Bound (h_dir), and Subset Pattern Databases (PDBs).
# Authored by Google Gemini 4 Neon for about a dollar.

DIRS = StaticArray[
  {0, -1}, # 0: U
  {0, 1},  # 1: D
  {-1, 0}, # 2: L
  {1, 0},  # 3: R
]
OPP_DIR  = StaticArray[1, 0, 3, 2]
DIR_CHAR = StaticArray['U', 'D', 'L', 'R']

class RobotMaze
  getter num_cells : Int32
  getter start_cell : Int32
  getter bits : Int32
  getter shift : Int32
  getter mask : UInt64
  getter is_tree : Bool
  # Flattened [cell * 4 + dir] -> next_cell
  getter next_cell : Array(Int16)
  # rev_cell[cell * 4 + dir] -> list of predecessor cells p where next_cell[p, dir] == cell
  getter rev_cell : Array(Array(Int16))
  getter true_dist : Array(Int16)
  # need_dir[cell * 4 + dir] -> minimum moves in direction `dir` required to reach shelter (cell 0)
  getter need_dir : Array(Int16)

  def initialize(grid : Array(Array(Char)), sx : Int32, sy : Int32, shift : Int32)
    h = grid.size
    w = grid[0].size

    # First locate this robot's shelter via BFS from start
    seen = Hash(Tuple(Int32, Int32), Bool).new
    q = [{sx, sy}]
    seen[{sx, sy}] = true
    gx = -1
    gy = -1
    head = 0
    while head < q.size
      x, y = q[head]
      head += 1
      if grid[y][x] == 'S'
        raise "Multiple shelters in one robot component" if gx != -1
        gx, gy = x, y
      end
      4.times do |d|
        nx = x + DIRS[d][0]
        ny = y + DIRS[d][1]
        next if nx < 0 || nx >= w || ny < 0 || ny >= h
        next if grid[ny][nx] == '#'
        unless seen.has_key?({nx, ny})
          seen[{nx, ny}] = true
          q << {nx, ny}
        end
      end
    end
    raise "No shelter reachable from robot at (#{sx}, #{sy})" if gx == -1

    # Now BFS from shelter (gx, gy) so shelter gets cell ID 0
    coord_to_id = Hash(Tuple(Int32, Int32), Int32).new
    coords = Array(Tuple(Int32, Int32)).new
    @true_dist = Array(Int16).new
    @need_dir = Array(Int16).new

    coord_to_id[{gx, gy}] = 0
    coords << {gx, gy}
    @true_dist << 0_i16
    4.times { @need_dir << 0_i16 }

    edges = 0
    head = 0
    while head < coords.size
      x, y = coords[head]
      uid = head
      head += 1

      4.times do |d|
        nx = x + DIRS[d][0]
        ny = y + DIRS[d][1]
        next if nx < 0 || nx >= w || ny < 0 || ny >= h
        next if grid[ny][nx] == '#'
        edges += 1

        unless coord_to_id.has_key?({nx, ny})
          vid = coords.size
          coord_to_id[{nx, ny}] = vid
          coords << {nx, ny}
          @true_dist << (@true_dist[uid] + 1_i16)

          base = uid * 4
          4.times { |k| @need_dir << @need_dir[base + k] }
          # Going from v back to u requires OPP_DIR[d]
          @need_dir[vid * 4 + OPP_DIR[d]] += 1_i16
        end
      end
    end

    @num_cells = coords.size
    @is_tree = (edges // 2 == @num_cells - 1)
    @start_cell = coord_to_id[{sx, sy}]

    b = 1
    while (1 << b) < @num_cells
      b += 1
    end
    @bits = b
    @shift = shift
    @mask = (1_u64 << b) - 1_u64

    @next_cell = Array(Int16).new(@num_cells * 4, 0_i16)
    @rev_cell = Array(Array(Int16)).new(@num_cells * 4) { Array(Int16).new(2) }

    coords.each_with_index do |(x, y), uid|
      4.times do |d|
        nx = x + DIRS[d][0]
        ny = y + DIRS[d][1]
        nid = if nx >= 0 && nx < w && ny >= 0 && ny < h && grid[ny][nx] != '#'
                coord_to_id[{nx, ny}].to_i16
              else
                uid.to_i16
              end
        @next_cell[uid * 4 + d] = nid
        @rev_cell[nid.to_i32 * 4 + d] << uid.to_i16
      end
    end
  end
end

class PDB
  getter robots : Array(Int32)
  getter shifts : Array(Int32)
  getter masks : Array(UInt64)
  getter strides : Array(Int32)
  getter dists : Array(Int16)

  def initialize(all_robots : Array(RobotMaze), @robots : Array(Int32))
    k = @robots.size
    @shifts = Array(Int32).new(k) { |i| all_robots[@robots[i]].shift }
    @masks = Array(UInt64).new(k) { |i| all_robots[@robots[i]].mask }
    @strides = Array(Int32).new(k, 1)

    total = 1
    k.times do |i|
      @strides[i] = total
      total *= all_robots[@robots[i]].num_cells
    end

    @dists = Array(Int16).new(total, -1_i16)
    @dists[0] = 0_i16

    # Pre-fetch per-subset arrays for speed
    revs = Array(Array(Array(Int16))).new(k) { |i| all_robots[@robots[i]].rev_cell }
    ncells = Array(Int32).new(k) { |i| all_robots[@robots[i]].num_cells }

    queue = Array(Int32).new(total)
    queue << 0
    head = 0

    cur_cells = Array(Int32).new(k, 0)
    rev_lists = Array(Array(Int16)).new(k) { Array(Int16).new }

    while head < queue.size
      cur = queue[head]
      head += 1
      nd = @dists[cur] + 1_i16

      tmp = cur
      k.times do |i|
        n = ncells[i]
        cur_cells[i] = tmp % n
        tmp //= n
      end

      4.times do |d|
        possible = true
        k.times do |i|
          lst = revs[i][cur_cells[i] * 4 + d]
          if lst.empty?
            possible = false
            break
          end
          rev_lists[i] = lst
        end
        next unless possible

        expand_predecessors(0, 0, k, rev_lists, nd, queue)
      end
    end
  end

  private def expand_predecessors(i : Int32, acc : Int32, k : Int32, rev_lists : Array(Array(Int16)), nd : Int16, queue : Array(Int32))
    if i == k
      if @dists.unsafe_fetch(acc) == -1_i16
        @dists.unsafe_put(acc, nd)
        queue << acc
      end
      return
    end
    stride = @strides.unsafe_fetch(i)
    rev_lists.unsafe_fetch(i).each do |pcell|
      expand_predecessors(i + 1, acc + pcell.to_i32 * stride, k, rev_lists, nd, queue)
    end
  end

  @[AlwaysInline]
  def lookup(state : UInt64) : Int16
    idx = 0
    k = @robots.size
    i = 0
    while i < k
      cell = ((state >> @shifts.unsafe_fetch(i)) & @masks.unsafe_fetch(i)).to_i32
      idx += cell * @strides.unsafe_fetch(i)
      i += 1
    end
    d = @dists.unsafe_fetch(idx)
    d < 0 ? Int16::MAX : d
  end
end

class RegionSolver
  @grid : Array(Array(Char))
  @starts_xy : Array(Tuple(Int32, Int32))
  @robots : Array(RobotMaze)
  @all_trees : Bool
  @start_state : UInt64
  @pdbs : Array(PDB)

  def initialize(region_text : String)
    @grid = region_text.lines.map(&.chars)
    @starts_xy = Array(Tuple(Int32, Int32)).new
    @grid.each_with_index do |row, y|
      row.each_with_index do |ch, x|
        @starts_xy << {x, y} if ch == '@'
      end
    end

    @robots = Array(RobotMaze).new(@starts_xy.size)
    shift = 0
    @starts_xy.each do |sx, sy|
      rm = RobotMaze.new(@grid, sx, sy, shift)
      shift += rm.bits
      @robots << rm
    end
    raise "State exceeds 64 bits (#{shift} bits needed)" if shift > 64

    @all_trees = @robots.all?(&.is_tree)

    s = 0_u64
    @robots.each do |rm|
      s |= (rm.start_cell.to_u64 << rm.shift)
    end
    @start_state = s

    @pdbs = build_pdbs
  end

  private def build_pdbs : Array(PDB)
    k = @robots.size
    pdbs = Array(PDB).new
    return pdbs if k <= 1

    # Check if pairwise PDBs are cheap (all robots <= 150 cells -> pairs <= 22,500 states)
    max_cells = @robots.max_of(&.num_cells)
    return pdbs if max_cells * max_cells > 50_000

    # If k == 2 and pair fits, one pair PDB gives exact answer immediately
    if k == 2
      pdbs << PDB.new(@robots, [0, 1])
      return pdbs
    end

    # Compute all pairwise PDBs first to measure mutual conflict at start state
    pair_pdbs = Array(PDB).new
    pair_scores = Array(Tuple(Int32, Int32, Int32)).new # {conflict_score, i, j}
    (0...k).each do |i|
      ((i + 1)...k).each do |j|
        pdb = PDB.new(@robots, [i, j])
        pair_pdbs << pdb
        pd = pdb.lookup(@start_state).to_i32
        base = Math.max(@robots[i].true_dist[@robots[i].start_cell].to_i32,
                        @robots[j].true_dist[@robots[j].start_cell].to_i32)
        pair_scores << {pd - base, i, j}
      end
    end

    # Determine largest subset size m (<= k - 1, <= 4) with max_cells^m <= 120_000
    m = 2
    while m + 1 <= k - 1 && m + 1 <= 4
      if max_cells.to_i64 ** (m + 1) <= 120_000
        m += 1
      else
        break
      end
    end

    if m == 2
      # E.g. Region 4 (3 robots, 127 cells each): all 3 pairs
      return pair_pdbs
    end

    if m == 3 && k <= 5
      # E.g. Region 1 (4 robots -> 4 triples), Region 3 (5 robots -> 10 triples)
      (0...k).each do |i|
        ((i + 1)...k).each do |j|
          ((j + 1)...k).each do |l|
            pdbs << PDB.new(@robots, [i, j, l])
          end
        end
      end
      return pdbs
    end

    # General larger-k case (e.g. Region 2: 12 robots, 17 cells -> m = 4, 83,521 states/quad)
    # Build conflict matrix from pairs
    conflict = Array.new(k) { Array.new(k, 0) }
    pair_scores.each do |sc, i, j|
      conflict[i][j] = sc
      conflict[j][i] = sc
    end

    chosen_sets = Set(Array(Int32)).new

    # 1. Partition all robots greedily into disjoint m-tuples maximizing internal conflict
    unused = (0...k).to_a
    while unused.size >= m
      # Pick pair in unused with highest conflict
      best_i = unused[0]
      best_j = unused[1]
      best_sc = -1
      unused.each_with_index do |a, ai|
        ((ai + 1)...unused.size).each do |bi|
          b = unused[bi]
          if conflict[a][b] > best_sc
            best_sc = conflict[a][b]
            best_i = a
            best_j = b
          end
        end
      end
      group = [best_i, best_j]
      unused.delete(best_i)
      unused.delete(best_j)

      while group.size < m
        best_r = unused[0]
        best_sum = -1
        unused.each do |cand|
          sum = group.sum { |g| conflict[cand][g] }
          if sum > best_sum
            best_sum = sum
            best_r = cand
          end
        end
        group << best_r
        unused.delete(best_r)
      end

      group.sort!
      if chosen_sets.add?(group)
        pdbs << PDB.new(@robots, group)
      end
    end

    # 2. Add several overlapping high-conflict m-tuples seeded by top conflicting pairs
    pair_scores.sort_by! { |sc, _, _| -sc }
    pair_scores.each do |_, i, j|
      break if pdbs.size >= 8
      group = [i, j]
      while group.size < m
        best_r = -1
        best_sum = -1
        k.times do |cand|
          next if group.includes?(cand)
          sum = group.sum { |g| conflict[cand][g] }
          if sum > best_sum
            best_sum = sum
            best_r = cand
          end
        end
        group << best_r
      end
      group.sort!
      if chosen_sets.add?(group)
        pdbs << PDB.new(@robots, group)
      end
    end

    pdbs
  end

  @[AlwaysInline]
  private def heuristic(state : UInt64) : Int16
    best = 0_i16

    if @all_trees
      mu = 0_i16
      md = 0_i16
      ml = 0_i16
      mr = 0_i16
      n = @robots.size
      i = 0
      while i < n
        rm = @robots.unsafe_fetch(i)
        cell = ((state >> rm.shift) & rm.mask).to_i32
        base = cell * 4
        nd = rm.need_dir
        u = nd.unsafe_fetch(base)
        d = nd.unsafe_fetch(base + 1)
        l = nd.unsafe_fetch(base + 2)
        r = nd.unsafe_fetch(base + 3)
        mu = u if u > mu
        md = d if d > md
        ml = l if l > ml
        mr = r if r > mr
        i += 1
      end
      best = mu + md + ml + mr
    else
      @robots.each do |rm|
        cell = ((state >> rm.shift) & rm.mask).to_i32
        d = rm.true_dist.unsafe_fetch(cell)
        best = d if d > best
      end
    end

    p_count = @pdbs.size
    j = 0
    while j < p_count
      v = @pdbs.unsafe_fetch(j).lookup(state)
      return Int16::MAX if v == Int16::MAX
      best = v if v > best
      j += 1
    end

    best
  end

  @[AlwaysInline]
  private def step_state(state : UInt64, dir : Int32) : UInt64
    nxt = 0_u64
    n = @robots.size
    i = 0
    while i < n
      rm = @robots.unsafe_fetch(i)
      cell = ((state >> rm.shift) & rm.mask).to_i32
      ncell = rm.next_cell.unsafe_fetch(cell * 4 + dir).to_u64
      nxt |= (ncell << rm.shift)
      i += 1
    end
    nxt
  end

  # Verify a sequence of moves directly on the original raw grid
  private def verify_moves(moves : Array(UInt8)) : Bool
    h = @grid.size
    w = @grid[0].size
    pos = @starts_xy.dup
    moves.each do |dir|
      dx, dy = DIRS[dir]
      pos.size.times do |i|
        x, y = pos[i]
        nx = x + dx
        ny = y + dy
        if nx >= 0 && nx < w && ny >= 0 && ny < h && @grid[ny][nx] != '#'
          pos[i] = {nx, ny}
        end
      end
    end
    pos.all? { |x, y| @grid[y][x] == 'S' }
  end

  def solve : Tuple(Int32, Int64, Int16)
    h0 = heuristic(@start_state)
    return {0, 0_i64, 0_i16} if @start_state == 0_u64

    # Single hash map: >= 0 means open with g-value, < 0 means closed with -(g + 1)
    g_cost = Hash(UInt64, Int16).new(initial_capacity: 1024)
    parent = Hash(UInt64, Tuple(UInt64, UInt8)).new(initial_capacity: 1024)

    g_cost[@start_state] = 0_i16

    buckets = Array(Array(UInt64)).new(h0.to_i32 + 64) { Array(UInt64).new }
    buckets[h0.to_i32] << @start_state
    cur_f = h0.to_i32
    expanded = 0_i64

    while cur_f < buckets.size
      bucket = buckets[cur_f]
      if bucket.empty?
        cur_f += 1
        next
      end

      # LIFO pop favors larger g / smaller h on ties
      cur = bucket.pop
      val = g_cost[cur]
      next if val < 0 # already closed

      g = val
      g_cost[cur] = -(g + 1_i16) # mark closed
      expanded += 1

      if cur == 0_u64
        # Reconstruct and verify moves on raw grid
        moves = Array(UInt8).new(g.to_i32)
        s = cur
        while s != @start_state
          prev, dir = parent[s]
          moves << dir
          s = prev
        end
        moves.reverse!
        raise "Verification failed!" unless verify_moves(moves)
        return {g.to_i32, expanded, h0}
      end

      new_g = g + 1_i16

      4.times do |d|
        nxt = step_state(cur, d)
        next if nxt == cur

        old = g_cost.fetch(nxt, Int16::MAX)
        next if old < 0 || old <= new_g

        h = heuristic(nxt)
        next if h == Int16::MAX

        g_cost[nxt] = new_g
        parent[nxt] = {cur, d.to_u8}

        nf = new_g.to_i32 + h.to_i32
        while buckets.size <= nf
          buckets << Array(UInt64).new
        end
        buckets[nf] << nxt
      end
    end

    raise "No solution found!"
  end
end

fpath = ARGV.first? || "input"
text = File.read(fpath).strip
t_total = Time.instant
prod = 1_i64

text.split("\n\n").each_with_index do |reg_text, idx|
  t0 = Time.instant
  solver = RegionSolver.new(reg_text)
  t_prep = Time.instant - t0

  t1 = Time.instant
  dist, expanded, h0 = solver.solve
  t_search = Time.instant - t1

  puts "Region #{idx + 1}: dist=#{dist} (h0=#{h0}, expanded=#{expanded}, prep=#{(t_prep.total_milliseconds).round(1)}ms, search=#{(t_search.total_milliseconds).round(1)}ms)"
  prod *= dist
end

puts "Product: #{prod} (total #{((Time.instant - t_total).total_milliseconds).round(1)}ms)"
