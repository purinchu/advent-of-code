def read_lines(fpath : String)
  return File.read_lines(fpath).map &.to_i
end

def slurp(fpath : String)
  return File.read(fpath)
end

begin
  points = slurp(ARGV[0]).chomp
rescue err
  puts "#{err}"
  exit 1
end

# each char is the index of the next "waypoint"
# we need to count how far we go in total to
# go from the start (red) to the final waypoint
# roygbv are the 6 waypoints

offset = {
  'r' => 0,
  'o' => 1,
  'y' => 2,
  'g' => 3,
  'b' => 4,
  'v' => 5,
}

cur = 0
dist = 0
num_keys = offset.keys.size

points.each_char { |ch|
# puts "char: #{ch}"
  next_cell = offset[ch]
  if next_cell < cur
    next_cell += num_keys
  end
  dist += (next_cell == cur) ? num_keys : (next_cell - cur)
# puts "char: #{ch}=>#{next_cell}, dist #{next_cell - cur}"
  cur = next_cell % num_keys
}

puts "#{dist}"
