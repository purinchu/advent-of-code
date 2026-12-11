enum Inst
  Add
  Subtract
end

enum CondCode
  IfLT
  IfGT
  Always
end

record Opcode, op : Inst, val : Int64, cc : CondCode, pred : Int64

class Puzzle
  @insts = [] of Opcode
  @acc   = 0i64

  def initialize(fpath : String)
    File.read_lines(fpath).each { |line|
      op = Inst::Add
      cc = CondCode::Always
      val = 0i64
      pred = 0i64

      res = line.split(" if acc ")
      base, cond = res if res.size == 2
      base, cond = res.first, "" if res.size == 1

      raise "will never be nil" if cond.nil?

      # handle base op
      case base
      when /^acc = acc \+ ([+-]?\d+)$/
        val = $1.to_i64
        op = Inst::Add
      when /^acc = ([+-]?\d+) - acc$/
        val = $1.to_i64
        op = Inst::Subtract
      else
        raise "Unknown input #{line}"
      end

      # support conditionality
      case cond
      when /> ([+-]?\d+)$/
        cc = CondCode::IfGT
        pred = $1.to_i64
      when /< ([+-]?\d+)$/
        cc = CondCode::IfLT
        pred = $1.to_i64
      when .empty?
      when nil
      else
        raise "Unknown condition #{cond} for line #{line}"
      end

      @insts << Opcode.new(op, val, cc, pred)
    }
  end

  def set_acc(new_acc : Int64)
    @acc = new_acc
  end

  def run
    @insts.each { |inst|
      if inst.cc == CondCode::IfLT && @acc >= inst.pred ||
          inst.cc == CondCode::IfGT && @acc <= inst.pred
        next
      end
      case inst.op
      when Inst::Add      then @acc += inst.val
      when Inst::Subtract then @acc = inst.val - @acc
      end
    }
  end
end

begin
  puzzle = Puzzle.new(ARGV.first? || "input")
  puzzle.set_acc(2026)
  puzzle.run
  puts "#{puzzle.@acc}"

  #puzzle.@insts.each { |op|
  #  puts op
  #}

rescue err
  puts "#{err}"
  exit 1
end
