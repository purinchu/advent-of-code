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
end

begin
  puzzle = Puzzle.new(ARGV[0])

  #edges_by_rank = puzzle.@edges.keys.sort_by { |k| puzzle.@edges[k].size }.reverse.first
  groups = puzzle.@edges.keys.group_by { |k| puzzle.@edges[k].size }
  puts "Loaded #{puzzle.@edges.size} edges"
  puts "Groups:"

  # far too many nodes with 4 edges to them :(
  #
  # Wasted a first try on one of 1,521 nodes that are in the middle somewhere.
  #
  # But from looking at the groups above, we can tell which are corners and
  # edges. The nodes with edge-rank 2 are the corners, and 3 are the edges.
  # The grid itself in the input might be 40x40, as there are 4 corner nodes,
  # 156 edge nodes, for 160 total outer nodes (or 160 / 4 = 40 width/height,
  # assuming the map is a square).
  #
  # So, start from all rank 2/3 nodes, see which nodes you can reach from
  # there. Add those to a queue of nodes to process, see which nodes you can
  # reach from any of them, and so on. Whichever node you reach last should be
  # the one in the middle, as you unwrap one ring after another.
  groups.each { |k, v|
    puts "  num edges: #{k}, v size: #{v.size}"
  }
  queue = Array(Int32).new
  last_val : Int32 = 0
  seen = Set(Int32).new
  queue.concat(groups[2])
  queue.concat(groups[3])
  seen.concat(queue)

  while !queue.empty?
    n = queue.shift
    last_val = n
    seen.add(n)
    new_connections = puzzle.@edges[n].to_set - seen
    queue.concat(new_connections)
  end

  puts "Last node seen (middle) is #{last_val}"
rescue err
  puts "#{err}"
  exit 1
end
