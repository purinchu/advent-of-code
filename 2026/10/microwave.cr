enum Cmd
  Divide
  Multiply
  Append
  ToOct
  Backspace
  ReplaceWith
end

record BtnCommand, cmd : Cmd, x : Int32, y : Int32

class Puzzle
  @buttons  = [] of String
  @commands = [] of BtnCommand

  private def decode(btn : String) : BtnCommand
    x = 0
    y = 0

    if btn.starts_with?("[/")
      cmd = Cmd::Divide
      x = btn[2].to_i
    elsif btn.starts_with?("[*")
      cmd = Cmd::Multiply
      x = btn[2].to_i
    elsif btn === "[oct]"
      cmd = Cmd::ToOct
    elsif btn === "[bksp]"
      cmd = Cmd::Backspace
    elsif btn[2..3] === "->"
      cmd = Cmd::ReplaceWith
      x = btn[4].to_i # value to use as replacement
      y = btn[1].to_i # value to use as replacee
    elsif /^[[][0-9]]$/ === btn
      cmd = Cmd::Append
      x = btn[1].to_i
    else
      raise "Unknown btn #{btn}"
    end

    BtnCommand.new(cmd, x, y)
  end

  def initialize(fpath : String)
    @buttons = File.read_lines(fpath)
    @commands = @buttons[0].split(" ").map { |btn| decode(btn) }
  end
end

def apply_button(btn : BtnCommand, cur : Int32) : Int32
  str_val = cur.to_s # most ops deal with the decimal str version of val

  new_val = case btn.cmd
  when Cmd::Divide
   #puts "#{cur} / #{btn.x}"
    (cur / btn.x).to_i32
  when Cmd::Multiply
   #puts "#{cur} * #{btn.x}"
    cur * btn.x
  when Cmd::Append
   #puts "#{cur} . #{btn.x}"
    if cur > 0
      cur * 10 + btn.x
    else
      btn.x
    end
  when Cmd::ToOct
   #puts "oct(#{cur})"
    cur.to_s(base: 8).to_i32
  when Cmd::Backspace
   #puts "#{cur} ^H"
    (cur / 10).to_i32
  when Cmd::ReplaceWith
   #puts "#{cur} =~ s/#{btn.y}/#{btn.x}"
    cur.to_s.gsub(btn.y.to_s,btn.x.to_s).to_i32
  else
    raise "Unsupported enum"
  end

  res = (new_val <= 9999) ? new_val : cur
  return res
end

begin
  puzzle = Puzzle.new(ARGV[0])
  results = Set(Int32).new(32000)
  queue = [] of Int32

  # we need to see what numbers we can find using any number of button presses
  # presumably it all terminates... to do this, start from a start value (0),
  # press every button, see what new numbers we get.  Add those new numbers to
  # queue to see what happens after we press every button.  Add only *new*
  # numbers from there, and so on until we stop seeing anything new.
  queue << 0
  new_vals = Set(Int32).new(puzzle.@commands.size)

  while !queue.empty?
    cur = queue.shift

    new_vals.clear
    new_vals.concat(puzzle.@commands.map { |btn| apply_button(btn, cur) })

    queue.concat(new_vals - results)
    results.concat(new_vals)
  end

  puts "sum: #{results.each.sum}"
rescue err
  puts "#{err}"
  exit 1
end
