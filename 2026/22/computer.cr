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

# partition of consecutive values that may be in solution space. ALWAYS
# a finite half-open range (x...y aka [x,y) )
alias Part = Range(Int64,Int64)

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

  # Splits up a range into op-taken and passthru parts based on the provided
  # opcode. Either (but not both) may be nil in the resulting tuple, to
  # represent empty ranges, but if the range is not empty it will be bounded
  # [x,y) style. The input must always be bounded [x,y) style.
  def split_range_at_predicate(r : Part, inst : Opcode) : Tuple(Part | Nil, Part | Nil)
    #raise "invalid range" if r.begin.nil? || r.end.nil?

    case inst.cc
    in CondCode::Always
      return {r, nil}
    in CondCode::IfLT
      return {r, nil} if r.end <= inst.pred   # completely within condition range
      return {nil, r} if r.begin >= inst.pred # completely outside condition range

      op_taken = Part.new(r.begin,   inst.pred, exclusive: true)
      passthru = Part.new(inst.pred, r.end,     exclusive: true)
      return {op_taken, passthru}
    in CondCode::IfGT
      return {r, nil} if r.begin > inst.pred  # completely within condition range
      return {nil, r} if r.end <= (inst.pred + 1)  # completely outside condition range

      op_taken = Part.new(inst.pred + 1, r.end,     exclusive: true)
      passthru = Part.new(r.begin,   inst.pred + 1, exclusive: true)
      return {op_taken, passthru}
    end
  end

  # returns the intersection of the two partitions, which must both be in [x,y)
  # format. The result will be in that format, or nil if the intersection is
  # empty.
  @[AlwaysInline]
  def range_intersect(r1 : Part, r2 : Part) : Part | Nil
    return nil if r1.begin >= r2.end || r1.end <= r2.begin
    nb = {r1.begin,r2.begin}.max
    ne = {r1.end,  r2.end  }.min
    Part.new(nb, ne, exclusive: true)
  end

  @[AlwaysInline]
  def part_size(p : Part) : Int64
    p.end - p.begin # assumes exclusive range only
  end

  def simplify_ranges(ps : Array(Part)) : Array(Part)
    outps = ps
      .sort_by { |p| p.begin }
      .reduce([] of Part) { |acc, p|
      if acc.empty?
        acc << p
      else
        l = acc.pop
        if l.end >= p.begin
          # subsume into a potentially-larger partition
          acc << Part.new(l.begin, p.end, exclusive: true)
        else
          acc.concat({l, p})
        end
      end
    }
    outps
  end

  # returns up to two discrete input ranges that would map to the given output
  # range passed in r.  r *MUST* be fully on one side or the other of any
  # condition codes. We might need two outputs depending on where the reversed
  # range would go. Potentially both results will be nil if the output is
  # impossible to reach from the given opcode!
  def reverse_op(r : Part, inst : Opcode) : Tuple(Part | Nil, Part | Nil)
    # first reverse the operation unilaterally. It's linear so it will have the
    # same input range size as the given output range.
    if inst.op == Inst::Add
      rrev = Part.new(r.begin - inst.val, r.end - inst.val, exclusive: true)
    else
      raise "oops" unless inst.op == Inst::Subtract
      # this one is interesting because it's a self-reversing opcode but we
      # need to be careful with the half-open criteria. e.g. reversing
      # acc = 10 - acc with [3,6) should give [5,8) ( [10-6+1,10-3+1) )
      rrev = Part.new(inst.val + 1 - r.end, inst.val + 1 - r.begin, exclusive: true)
    end

    #puts "for #{inst}, #{r} reverse to #{rrev} before condition checks"
    # the opcode applied always, so return the input as-is
    return {rrev,nil} if inst.cc == CondCode::Always

    # once reversed, the reversed input range may overlap with the condition
    # predicate if so, we must account for what happens if the condition was
    # taken (opcode executed) or not taken (opcode not executed). It is
    # possible that the value for opcode-not-executed is still in the desired
    # output range! So we need to split into two portions:
    # 1. post-op range (only that inside of pre-op opcode condition) that
    #    intersects desired output range. Might be null set!
    # 2. no-op range that intersects desired output range. This might be a null
    #    set!

    rrev_op_taken, _             = split_range_at_predicate(rrev, inst)
    _            , rrev_passthru = split_range_at_predicate(r   , inst)

    # we already know that rrev_op_taken is valid as-is because we reversed it
    # from the output we want and it would cause the opcode to execute. However
    # only the part of the passthru that is itself valid in our output should
    # be assumed to be a workable input.
    rrev_passthru = range_intersect(rrev_passthru, r) unless rrev_passthru.nil?
    {rrev_op_taken, rrev_passthru}
  end

  def run(desired_acc : Int64, debug : Bool = false, steps : Int32 = 200) : Array(Part)
    cur = desired_acc

    out_parts = [] of Part
    out_parts << Part.new(cur, cur + 1, exclusive: true)

    # go through the program's instruction in reverse order and try to map the
    # desired output value(s) to the corresponding inputs. For each input we
    # must ensure that a corresponding pre-op condition is actually met, if
    # present.
    @insts.reverse.each_with_index { |inst, idx|
      new_parts = [] of Part
      out_parts.each { |p|
        p1, p2 = reverse_op(p, inst)
        new_parts << p1 unless p1.nil?
        new_parts << p2 unless p2.nil?
      }

      #new_parts = new_parts.sort_by { |r| r.begin }.uniq
      new_parts = simplify_ranges(new_parts)

      if debug
        puts "output values: #{out_parts} mapped to #{new_parts}"
      else
        puts "#{idx} -- new_parts size: #{new_parts.size}"
      end

      out_parts = new_parts
      return out_parts if steps == idx
    }

    return out_parts
  end
end

begin
  puzzle = Puzzle.new(ARGV.first? || "input")
  parts = puzzle.run(2026, debug: false)
  puts "number of final part ranges: #{parts.size}"
  #sum = parts.reduce(0i64) { |acc, p| acc += puzzle.part_size(p).to_i64}
  sum = parts.map { |p| puzzle.part_size(p) }.sum
  puts " --> #{sum}"

rescue err
  puts "#{err}"
  err.backtrace.each { |l| puts l }
  exit 1
end
