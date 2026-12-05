class Puzzle
  @barcodes = [] of String

  def initialize(fpath : String)
    @barcodes = File.read_lines(fpath)

    puts "Read in #{@barcodes.size} barcodes"
  end
end

# not used
# return the min-length string that, if 'base' were repeated forever from here,
# would equal 'rem'. '?' may wildcard any of six chars in [roygbv]
def build_inst(base : String, rem : String) : String
  # check for base cases
  return base if rem.empty? || base == rem

  puts "base: '#{base}', rem: '#{rem}'"

  ch, rest = rem[0], rem[1..]
  b_ch, b_rest = "", base

  if !base.empty?
    b_ch, b_rest = base[0], base[1..]
  end

  if b_ch == ch
    # b_ch must be defined and non-wildcard, keep advancing
    return build_inst(b_rest + b_ch, rest)
  end

  # no wildcard? Insert the needed char and try again
  if ch != '?'
    return build_inst(ch + base, rem)
  end

  # we must have a wildcard. Look at all possibilities and choose the
  # best. Note that our base might be empty in this situation! We don't actually
  # *have* to recursively generate all 6 though... we can accept any char so we
  # can just strip off the wildcard, rotate the base and keep going(?)

  extra_ch = %w[r o y g b v]
  opts = extra_ch
    .select { |ech| ech != b_ch }
    .map    { |ech| build_inst(base + ech, rem[1..]) }
  if b_ch.is_a?(String)
    opts << build_inst(b_rest + b_ch, rem[1..])
  end

  least_str = opts.min_by { |s| s.size }
  best_str  = opts.select { |s| s.size == least_str.size }.uniq
  if best_str.size != 1
    best_str.each { |opt| puts "This could work: #{opt}" }
    raise "Something happened with there being too many good options!"
  end

  return best_str[0]
end

# not used
def add_entries(valid_ch : Array(Char), filt : Regex, base : String, wcs : Array(String), dest : Array(String))
  return if wcs.empty?
  node, rest = wcs[0], wcs[1..]

  # more to go before we can add to the dest array
  if node[0] != '?'
    base2 = base + node

    if rest.empty?
      base3 = base2
      while base3.size < filt.source.size
        base3 = base3 + base2
      end
      dest << base2 if filt.matches?(base3)
    else
      add_entries(valid_ch, filt, base2, rest, dest)
    end
  else
    # wildcard, iterate over all possibilities from 1..size
    0.upto(node.size) { |ch_size|
      valid_ch.each_repeated_combination(ch_size) { |chars|
        base2 = base + chars.join

        if rest.empty?
          base3 = base2
          while base3.size < filt.source.size
            base3 = base3 + base2
          end
          dest << base2 if filt.matches?(base3)
        else
          add_entries(valid_ch, filt, base2, rest, dest)
        end
      }
    }
  end

end

# brute force baby!
def add_entries2(valid_ch : Array(Char), filt : Regex)
  1.upto(filt.source.size) { |ch_size|
    arr = [] of Array(Char)
    1.upto(ch_size) { |_| arr << valid_ch } # init array of valid chars

    Indexable.each_cartesian(arr, reuse = true) { |combo|
      chunk = combo.join
      base3 = chunk
      while base3.size < filt.source.size
        base3 = base3 + chunk
      end
      if filt.matches?(base3)
        return chunk # first match we find will by definition be shortest
      end
    }
  }
  raise "Couldn't find match"
end

def gen_candidate(templ : String) : String
  wcs = templ.split(/(\?+)/)

  all_ltrs = templ.gsub('?', "").chars.uniq

  if all_ltrs.empty?
    all_ltrs = %w[r o y g b v].map &.[0]
  end

  filt = Regex.new("^" + templ.gsub('?', '.'))
  return add_entries2(all_ltrs, filt)
end

begin
  puzzle = Puzzle.new(ARGV[0])

  sum = 0
  puzzle.@barcodes.each { |b|
    str = gen_candidate(b)
    sum += str.size
  }
  puts "#{sum}"
rescue err
  puts "#{err}"
  exit 1
end

