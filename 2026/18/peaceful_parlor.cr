enum EdgeState
  Undecided
  Absent
  Present
end

# Selected edges form paths until the complete circuit closes. Keep their
# endpoints and sizes, and undo joins in reverse order when backtracking.
class PathComponents
  record Join, parent : Int32, child : Int32, first : Int32, last : Int32

  def initialize(cell_count : Int32, @trace_count : Int32)
    @parent = Array(Int32).new(cell_count) { |cell| cell }
    @size = Array(Int32).new(cell_count, 1)
    @first = @parent.dup
    @last = @parent.dup
    @joins = [] of Join
  end

  private def root(cell : Int32) : Int32
    # Union by size keeps lookups short without path compression to undo.
    while @parent[cell] != cell
      cell = @parent[cell]
    end
    cell
  end

  def endpoints(cell : Int32) : Tuple(Int32, Int32)
    leader = root(cell)
    {@first[leader], @last[leader]}
  end

  def size_at(cell : Int32) : Int32
    @size[root(cell)]
  end

  def premature_closure?(a : Int32, b : Int32) : Bool
    leader = root(a)
    leader == root(b) && @size[leader] < @trace_count
  end

  def join(a : Int32, b : Int32) : Bool
    left, right = root(a), root(b)
    return @size[left] == @trace_count if left == right

    if @size[left] < @size[right]
      left, right = right, left
      a, b = b, a
    end

    @joins << Join.new(left, right, @first[left], @last[left])
    @first[left] = @first[left] == a ? @last[left] : @first[left]
    @last[left] = @first[right] == b ? @last[right] : @first[right]
    @parent[right] = left
    @size[left] += @size[right]
    true
  end

  def checkpoint : Int32
    @joins.size
  end

  def rollback(checkpoint : Int32)
    while @joins.size > checkpoint
      join = @joins.pop
      @parent[join.child] = join.child
      @size[join.parent] -= @size[join.child]
      @first[join.parent] = join.first
      @last[join.parent] = join.last
    end
  end
end

class CircuitBoard
  UP    = 1
  RIGHT = 2
  DOWN  = 4
  LEFT  = 8

  TILE_MASKS = {
    '|' => UP | DOWN,
    '-' => LEFT | RIGHT,
    'F' => RIGHT | DOWN,
    '7' => LEFT | DOWN,
    'L' => RIGHT | UP,
    'J' => LEFT | UP,
  }

  PRINT_TIMES = {
    (UP | DOWN)    => 2,
    (LEFT | RIGHT) => 3,
    (RIGHT | DOWN) => 5,
    (LEFT | DOWN)  => 7,
    (RIGHT | UP)   => 11,
    (LEFT | UP)    => 13,
  }

  alias EdgeChoice = Tuple(Int32, EdgeState)
  record Alternative, edge : Int32, edge_checkpoint : Int32, path_checkpoint : Int32

  @edges = [] of Tuple(Int32, Int32)
  @tiles = [] of Int32
  @state = [] of EdgeState
  @changes = [] of Int32
  @unknown : Array(Int32)
  @paths : PathComponents? = nil

  def initialize(lines : Array(String))
    @width = lines.first?.try(&.size) || 0
    if @width == 0 || lines.any? { |line| line.size != @width }
      raise ArgumentError.new("expected a nonempty rectangular board")
    end

    chars = lines.flat_map(&.chars)
    @incident = Array(Array(Tuple(Int32, Int32))).new(chars.size) { [] of Tuple(Int32, Int32) }
    chars.each_with_index do |tile, cell|
      next if tile == '#'
      unless tile == '.' || TILE_MASKS.has_key?(tile)
        raise ArgumentError.new("unknown tile #{tile.inspect}")
      end

      @tiles << cell
      if cell % @width + 1 < @width && chars[cell + 1] != '#'
        add_edge(cell, cell + 1, RIGHT, LEFT)
      end
      if cell + @width < chars.size && chars[cell + @width] != '#'
        add_edge(cell, cell + @width, DOWN, UP)
      end
    end

    @selected = Array(Int32).new(chars.size, 0)
    @unknown = @incident.map(&.size)
    pending = [] of EdgeChoice
    @tiles.each do |cell|
      if mask = TILE_MASKS[chars[cell]]?
        available = 0
        @incident[cell].each do |edge, direction|
          available |= direction
          state = (mask & direction) == 0 ? EdgeState::Absent : EdgeState::Present
          pending << {edge, state}
        end
        if (mask & available) != mask
          raise ArgumentError.new("a fixed trace points outside the trace grid")
        end
      end
      unless enforce_degree(cell, pending)
        raise ArgumentError.new("a trace tile has fewer than two neighbors")
      end
    end
    unless propagate(pending)
      raise ArgumentError.new("the fixed traces are inconsistent")
    end
  end

  private def add_edge(a : Int32, b : Int32, from_a : Int32, from_b : Int32)
    edge = @edges.size
    @edges << {a, b}
    @state << EdgeState::Undecided
    @incident[a] << {edge, from_a}
    @incident[b] << {edge, from_b}
  end

  private def enforce_degree(cell : Int32, pending : Array(EdgeChoice)) : Bool
    needed = 2 - @selected[cell]
    unknown = @unknown[cell]
    return false if needed < 0 || needed > unknown
    return true if unknown == 0

    if needed == 0 || needed == unknown
      forced = needed == 0 ? EdgeState::Absent : EdgeState::Present
      @incident[cell].each do |edge, _|
        pending << {edge, forced} if @state[edge].undecided?
      end
    end
    true
  end

  private def propagate(pending : Array(EdgeChoice)) : Bool
    index = 0
    while index < pending.size
      edge, state = pending[index]
      index += 1
      saved = @state[edge]
      next if saved == state
      return false unless saved.undecided?

      a, b = @edges[edge]
      paths = @paths
      if state.present?
        return false if @selected[a] == 2 || @selected[b] == 2
        return false if paths && !paths.join(a, b)
        @selected[a] += 1
        @selected[b] += 1
      end
      @state[edge] = state
      @changes << edge
      @unknown[a] -= 1
      @unknown[b] -= 1
      forbid_shortcut(a, paths, pending) if state.present? && paths
      return false unless enforce_degree(a, pending) && enforce_degree(b, pending)
    end
    true
  end

  private def forbid_shortcut(cell : Int32, paths : PathComponents, pending : Array(EdgeChoice))
    return if paths.size_at(cell) == @tiles.size
    first, last = paths.endpoints(cell)

    # A path has only two ends. Only an edge between them could close it.
    @incident[first].each do |edge, _|
      next unless @state[edge].undecided?
      a, b = @edges[edge]
      pending << {edge, EdgeState::Absent} if a == last || b == last
    end
  end

  private def rollback_edges(checkpoint : Int32)
    while @changes.size > checkpoint
      edge = @changes.pop
      a, b = @edges[edge]
      if @state[edge].present?
        @selected[a] -= 1
        @selected[b] -= 1
      end
      @state[edge] = EdgeState::Undecided
      @unknown[a] += 1
      @unknown[b] += 1
    end
  end

  def print_cost : Int64
    total = 0_i64
    @tiles.each do |cell|
      next unless @selected[cell] == 2
      mask = 0
      @incident[cell].each do |edge, direction|
        mask |= direction if @state[edge].present?
      end
      y, x = cell.divmod(@width)
      total += PRINT_TIMES[mask] * (1_i64 + y + 1000_i64 * x)
    end
    total
  end

  private def next_edge(anchor : Int32, paths : PathComponents) : Int32?
    # Keep extending the same circuit, starting with its more constrained end.
    first, last = paths.endpoints(anchor)
    first, last = last, first if @unknown[last] < @unknown[first]
    {first, last}.each do |cell|
      @incident[cell].each do |edge, _|
        return edge if @state[edge].undecided?
      end
    end
    @state.index(EdgeState::Undecided)
  end

  def complete_circuit : Bool
    return false unless anchor = @tiles.first?
    # Grid edges alternate checkerboard colors around any closed circuit.
    light = @tiles.count do |cell|
      y, x = cell.divmod(@width)
      (x + y).even?
    end
    return false unless 2 * light == @tiles.size

    paths = PathComponents.new(@incident.size, @tiles.size)
    @paths = paths
    @edges.each_with_index do |(a, b), edge|
      return false if @state[edge].present? && !paths.join(a, b)
    end
    pending = [] of EdgeChoice
    @edges.each_with_index do |(a, b), edge|
      if @state[edge].undecided? && paths.premature_closure?(a, b)
        pending << {edge, EdgeState::Absent}
      end
    end
    return false unless propagate(pending)

    alternatives = [] of Alternative
    loop do
      edge = next_edge(anchor, paths)
      if edge.nil?
        return paths.size_at(anchor) == @tiles.size && @tiles.all? { |cell| @selected[cell] == 2 }
      end
      alternatives << Alternative.new(edge, @changes.size, paths.checkpoint)
      next if propagate([{edge, EdgeState::Present}])

      loop do
        alternative = alternatives.pop?
        return false if alternative.nil?
        rollback_edges(alternative.edge_checkpoint)
        paths.rollback(alternative.path_checkpoint)
        break if propagate([{alternative.edge, EdgeState::Absent}])
      end
    end
  end
end

if ARGV.size > 1
  STDERR.puts "Usage: #{PROGRAM_NAME} [input-file]"
  exit 1
end

begin
  board = CircuitBoard.new(File.read_lines(ARGV.first? || "input"))
  puts "Part 1: #{board.print_cost}"
  unless board.complete_circuit
    STDERR.puts "No single circuit can cover all trace tiles."
    exit 1
  end
  puts "Part 2: #{board.print_cost}"
rescue ex : File::Error | ArgumentError
  STDERR.puts ex.message
  exit 1
end
