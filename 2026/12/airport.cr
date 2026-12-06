class Puzzle
  def initialize(fpath : String)
    new_key = ->(h : Hash(Int32, Array(Int32)), key : Int32) { h[key] = [] of Int32 }
    @edges = Hash(Int32, Array(Int32)).new(new_key)

    insts = File.read_lines(fpath)
    insts.each { |line|
      /^(\d+)-([0-9,]+)$/.match(line)
      src, dest = $1.to_i, $2
      dests = dest.split(",")
      dests.each { |d|
        @edges[src].push(d.to_i)
        @edges[d.to_i].push(src)
      }
    }
  end

  def find_next_edge (cur_id : Int32, old : Int32) : Int32
    # an square-edge node will have 3 out edges, which will go back where we
    # came, into the interior, or the direction we want to go

    out_edges = @edges[cur_id]

    ignore = Set(Int32).new
    ignore << old
    ignore.concat (out_edges.select { |n| @edges[n].size === 4 })

    next_nodes = out_edges.to_set - ignore
    #puts "next nodes to visit: #{next_nodes}"
    raise "oops" if next_nodes.size != 1
    return next_nodes.to_a[0]
  end
end

alias Pos = Tuple(Int32, Int32)

# assumes the point p is already adjusted to be (0,0) centered
def rot(p : Pos, rot_amt : Int32)
  if rot_amt == 0
    p
  elsif rot_amt == 1
    {-p[1], p[0]}
  else
    raise "no"
  end
end

# assumes the point p is already adjusted to be (0,0) centered
def vflip(p : Pos, do_flip : Bool)
  if do_flip
    {-p[0], p[1]}
  else
    p
  end
end

# assumes the point p is already adjusted to be (0,0) centered
def hflip(p : Pos, do_flip : Bool)
  if do_flip
    {p[0], -p[1]}
  else
    p
  end
end

def swizzle_pos(p : Pos, c : Pos, rot_amt : Int32, hflip_ok : Bool, vflip_ok : Bool)
  # order of ops: rotate first, then hflip, then vflip
  adj = {p[0] - c[0], p[1] - c[1]}
  adj = rot(adj, rot_amt) # rot_amt == 0 or 1 (90 counter-clockwise)
  adj = hflip(adj, hflip_ok)
  adj = vflip(adj, vflip_ok)

  # re-translate to the actual origin
  {adj[0] + c[0], adj[1] + c[1]}
end

begin
  filename = ARGV.empty? ? "input" : ARGV[0]
  puzzle = Puzzle.new(filename)
rescue err
  puts "#{err}"
  exit 1
end

# positions of where nodes 1, 2 and 3 are supposed to be fixed in place,
# which is to be used to derive the position of light 7 or 2026
if filename.matches?(/^sample/)
  coords = [{11,20}, {10,22}, {12,20}]
  desired_light_id = 7
else
  coords = [{47,30}, {29,59}, {56,35}]
  desired_light_id = 2026
end
puts "Fixed light coords: #{coords}, looking for position of light #{desired_light_id}"

# we need to see about fixing every point to a position. To do this, start
# from 1 of the corners (doesn't matter which one) and trace along the edges
# until 2 more corners are reached. Trace from those 2 until you get to the
# 4th corner. At that point you have a grid system and can then go from the
# edge nodes to try to fix the nodes in the middle based on which other
# interior nodes they directly touch.

puts "Groups:"
groups = puzzle.@edges.keys.group_by { |k| puzzle.@edges[k].size }
groups.each { |k, v|
  puts "  num edges: #{k}, v size: #{v.size}"
}
queue = Array(Int32).new
seen = Set(Int32).new
pos = {} of Int32 => Pos # map light ids to position

# unilaterally assume the first node of edge rank 2 is the upper left.
# The first corners we hit from the two edges we can reach from here are
# connected by a straight line. We should then reach the fourth corner to
# complete the square
corner_ul = groups[2][0]

# fix our first position, {x,y}, x grows to the right, y grows down
x = 1
y = 1
pos[corner_ul] = {x, y}

seen << corner_ul

# trace around the square until we make it back to the upper-left corner.
# use a new dx/dy from dirs for each new corner
cur = puzzle.@edges[corner_ul][0] # pick one of the two edge nodes
old = corner_ul
dirs = [{1, 0}, {0, 1}, {-1, 0}, {0, -1}]
dx, dy = dirs.shift
maxx, maxy = 0, 0

while cur != corner_ul
  x += dx
  y += dy
  pos[cur] = {x, y}
  seen << cur
  #puts "At node #{cur}, pos = #{pos[cur]}"

  out_edges = puzzle.@edges[cur]
  if out_edges.size == 2
    # we're currently on the corner, change direction
    dx, dy = dirs.shift
  elsif out_edges.size != 3
    # o/w should be on edge, but make sure
    raise "fell off the grid edge at #{x},#{y} for #{cur}!"
  end

  next_node = puzzle.find_next_edge(cur, old)
  old, cur = cur, next_node
end

maxx = pos.values.map { |x, _| x }.max
maxy = pos.values.map { |_, y| y }.max

puts "Any leftover dirs?: #{dirs}"
puts "max extent: #{maxx}, #{maxy}"

# now trace along the edges and look for 4-edge neighbors. Wherever we have
# such neighbors, tag them with *every* possibility of their location based
# on their proximity to a node with a know position.  Once we have two known
# neighbors tag them, we can assign their position to the intersection of the
# two sets of possibilities, and then assign possible locations to their own
# neighbors not yet seen. Eventually we should assign positions to every
# node.

# for edges we know which of x/y is the fixed position, because 1 or max will
# be fixed, the other coord must be the row/col of the node on the edge.
# But in practice we rely on starting from just one corner and waiting to
# try to finalize a position until we've seen the same interior node twice.
# So in theory the positions should percolate outwards from a single corner
# and we don't need to rely on edge positions.
possible_locs = Hash(Int32, Array(Set(Pos))).new { |hash, key|
  hash[key] = Array(Set(Pos)).new
}

groups[3].each { |edge_node|
  # there can only be one interior location for an edge, it's the one where
  # x > 1 && x < maxx && y > 1 && y < maxy
  myx, myy = pos[edge_node]
  possibles =
    [{myx + 1, myy}, {myx - 1, myy}, {myx, myy + 1}, {myx, myy - 1}]
    .reject! { |x, y| x <= 1 || x >= maxx || y <= 1 || y >= maxy }
    .to_set

  raise "invalid possibles" if possibles.size != 1

  # now find the one interior node
  interior_neighbors = puzzle.@edges[edge_node].select { |neigh| puzzle.@edges[neigh].size == 4 }
  raise "can't find our only neighbor" if interior_neighbors.size != 1

  inner_node = interior_neighbors.to_a[0]
  if possible_locs.has_key?(inner_node)
    # only pre-assign a location from the top or left edge, this way the
    # size == 2 later will trigger at the right time when we start searching
    # interior nodes.
    possible_locs[inner_node] << possibles if myx == 1 || myy == 1
  else
    possible_locs[inner_node] << possibles
  end

  # we define possible locations but don't add any to the queue. Instead
  # we want to start off the search specifically from the upper-left
}

# find the interior node in common to the edges from the upper-left corner as the start point
upper_left_inner_node = puzzle.@edges[corner_ul]
  .map { |n| puzzle.@edges[n].to_set }
  .reduce { |a, b| a & b }
  .select { |n| puzzle.@edges[n].size == 4 } # eliminate the corner_ul
  .to_a

raise "I suck" if upper_left_inner_node.size != 1

queue = [] of Int32 # track newly-ready nodes with 2 location sets
queue << upper_left_inner_node[0]

while !queue.empty?
  n = queue.shift
  # intersect all possible location sets down to the one that this node
  # can be at
  final_opt = possible_locs[n].reduce { |a, b| a & b }.to_a
  if final_opt.size != 1
    raise "too many options for #{n}: #{final_opt} from #{possible_locs[n]}"
  end

  n_loc = final_opt[0]
  pos[n] = n_loc

  # now find neighbors of our newly-located node w/out a position
  interior_neighbors = puzzle.@edges[n]
    .select { |neigh| puzzle.@edges[neigh].size == 4 }
    .select { |neigh| !pos.has_key?(neigh) }
    .to_a

  # no neighbors?  Maybe we've reached the middle
  next if interior_neighbors.empty?

  # now work to give possible non-edge positions for its neighbors
  myx, myy = n_loc

  # we leave off {x,y}-1 possibilities since we should be going from upper
  # left to lower right. This helps to ensure there's always a unique
  # solution without duplicates.
  possibles =
    [{myx + 1, myy}, {myx, myy + 1}]
    .reject! { |x, y| x <= 1 || x >= maxx || y <= 1 || y >= maxy }
    .to_set
  raise "invalid possibles" if possibles.empty?

  interior_neighbors.each { |inner_node|
    possible_locs[inner_node] << possibles
    if possible_locs[inner_node].size == 2
      queue << inner_node
    end
  }
end

# Every interior node should be assigned a position by now. But in practice
# that's not reliable.  From the input I had it seems we can fix this up
# semi-reliably though I wish this were better.
missing = puzzle.@edges.keys.to_set - pos.keys.to_set
raise "Some nodes did not have positions assigned!" unless missing.empty?

midx = (1 + (maxx - 1) / 2).to_i
midy = (1 + (maxy - 1) / 2).to_i
middle_node = pos.keys.select { |k| pos[k] == {midx,midy} }.to_a[0]
puts "Middle node should be at #{midx},#{midy}, node id = #{middle_node}"

rotations = [0, 1]
flips     = [false, true]
ctr       = {midx, midy}

# remember these guys from 200 lines above? lol.  We check their
# post-transformation offsets from each other. The proper solution to our own
# rotation/flipping hijinks should be able to reproduce these offsets exactly.
expected_diffs = [0, 1, 2].each_combination(2).map { |arr|
  a, b = arr
  {coords[b][0] - coords[a][0], coords[b][1] - coords[a][1]}
}.to_a

puts "Expected offsets amongst the 3 test points are #{expected_diffs}"

rotations.each_cartesian(flips, flips) { |rot, hf, vf|
 #puts "Checking rot=#{rot}, hf=#{hf}, vf=#{vf}"
  new_offsets = [0, 1, 2].each_combination(2).map { |arr|
    a, b = arr
    # move our fixed lights using the current combo and see if we replicate our
    # expected deltas. We ensure we subtract and iterate over combinations
    # in the exact same way as expected_diffs above
    new_pos_a = swizzle_pos(pos[a + 1], ctr, rot, hf, vf)
    new_pos_b = swizzle_pos(pos[b + 1], ctr, rot, hf, vf)
    {new_pos_b[0] - new_pos_a[0], new_pos_b[1] - new_pos_a[1]}
  }.to_a

  next unless new_offsets == expected_diffs

  puts "matched offsets using rot=#{rot}, hf=#{hf}, vf=#{vf}"

  # we found the matching transformation, now transform the position for the
  # desired light ID using the same adjustments
  new_light_pos = swizzle_pos(pos[desired_light_id], ctr, rot, hf, vf)

  # last chance idiot-check, see if all final light positions are the same we
  # still haven't solved for the exact grid origin etc. post-transform, but we
  # can rely on the x/y translation offset we can calculate for the light test
  # point to be the same translation needed to fixup the light position. The
  # idiot check is to do this for all 3 test lights and ensure they resolve to
  # the same transformed final coord.
  final_pos_list = [] of Pos
  0.upto(2) { |n|
    light_pos = swizzle_pos(pos[n+1], ctr, rot, hf, vf)
    new_light_off = {new_light_pos[0] - light_pos[0], new_light_pos[1] - light_pos[1]}
    known_light_off = {coords[n][0] - light_pos[0], coords[n][1] - light_pos[1]}
    final_pos = {known_light_off[0] + new_light_pos[0], known_light_off[1] + new_light_pos[1]}
    final_pos_list << final_pos
  }

  final_pos_list.uniq!
  raise "Couldn't find a unique solution!" if final_pos_list.size != 1

  puts "the new position for the list should be #{final_pos_list[0]}"
  exit 0
}
