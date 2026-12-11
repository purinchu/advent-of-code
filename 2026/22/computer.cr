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

  def run(desired_acc : Int64, debug : Bool = false) : Set(Int64)
    cur = desired_acc

    out_set = Set(Int64).new
    out_set << cur

    # go through the program's instruction in reverse order and try to map the
    # desired output value(s) to the corresponding inputs. For each input we
    # must ensure that a corresponding pre-op condition is actually met, if
    # present.
    @insts.reverse.each_with_index { |inst, idx|
      in_set = Set(Int64).new # accumulate inputs that lead to our outputs

      if inst.op == Inst::Add
        out_set.each { |out_val|
          orig_acc = out_val - inst.val # find acc if the inst had executed

          # ensure the inst could have executed if there was a condition
          if inst.cc == CondCode::IfLT
            in_set << orig_acc if orig_acc < inst.pred
            in_set << out_val if out_val >= inst.pred
          elsif inst.cc == CondCode::IfGT
            in_set << orig_acc if orig_acc > inst.pred
            in_set << out_val if out_val <= inst.pred
          else
            # unconditional
            in_set << orig_acc
          end
        }
      else
        raise "oops" unless inst.op == Inst::Subtract
        out_set.each { |out_val|
          # The subtract opcode is its own inverse
          orig_acc = inst.val - out_val # find acc if the inst had executed

          # ensure the inst could have executed if there was a condition
          if inst.cc == CondCode::IfLT
            in_set << orig_acc if orig_acc < inst.pred
            in_set << out_val if out_val >= inst.pred
          elsif inst.cc == CondCode::IfGT
            in_set << orig_acc if orig_acc > inst.pred
            in_set << out_val if out_val <= inst.pred
          else
            # unconditional
            in_set << orig_acc
          end
        }
      end

      if debug
        puts "output values: #{out_set.to_a.sort} mapped to #{in_set.to_a.sort}"
      else
        puts "#{idx} -- out_set size: #{out_set.size}"
      end
      out_set = in_set
    }

    return out_set
  end
end

begin
  puzzle = Puzzle.new(ARGV.first? || "input")
  result_set = puzzle.run(2026)
  puts "#{result_set.size}"

  #puzzle.@insts.each { |op|
  #  puts op
  #}

rescue err
  puts "#{err}"
  exit 1
end
