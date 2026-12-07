enum NodeType
  Btwn
  Location
  Offset
end

record Node, name : String, type : NodeType, x : Int32, y : Int32, o1 : String, o2 : String
alias Pos = Tuple(Int32, Int32)

class Puzzle
  @nodes = {} of String => Node

  def initialize(fpath : String)
    File.read_lines(fpath).each { |line|
      name = line.split(" ")[0]
      type = NodeType::Location
      x, y = 0, 0
      o1, o2 = "", ""

      case line
      when /is at (\d+),(\d+)$/
        x, y = $1.to_i, $2.to_i
        type = NodeType::Location
      when /is ([+-]?\d+),([+-]?\d+) from ([A-Z]+)$/
        x, y = $1.to_i, $2.to_i
        o1 = $3
        type = NodeType::Offset
      when /is between ([A-Z]+) and ([A-Z]+)$/
        o1 = $1
        o2 = $2
        type = NodeType::Btwn
      else
        raise "Unknown line #{line}"
      end

      n = Node.new(name: name, type: type, x: x, y: y, o1: o1, o2: o2)
      @nodes[name] = n
    }
  end

  def evaluate(n_name : String) : Pos
    n = @nodes[n_name]

    case n.type
    when NodeType::Btwn
      a = evaluate(n.o1)
      b = evaluate(n.o2)
      {((a[0] + b[0])/2).to_i, ((a[1] + b[1])/2).to_i}
    when NodeType::Offset
      other = evaluate(n.o1)
      {n.x + other[0], n.y + other[1]}
    when NodeType::Location
      {n.x, n.y}
    else
      raise "Something wrong"
    end
  end
end

begin
  filename = ARGV.empty? ? "input" : ARGV[0]
  puzzle = Puzzle.new(filename)
  ans = puzzle.evaluate("SHOVEL")
  puts "#{ans}"
rescue err
  puts "#{err}"
  exit 1
end
