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

def dist_between(cur : Char, pt : Char)
  offset = {
    'r' => 0,
    'o' => 1,
    'y' => 2,
    'g' => 3,
    'b' => 4,
    'v' => 5,
  }

  num_keys = offset.keys.size

  cur_cell  = offset[cur]
  next_cell = offset[pt]

  dist = next_cell - cur_cell
  while dist <= 0
    dist += num_keys
  end

  return dist
end

# tally up the possible waypoints, as at each step we
# want to travel the largest possible remaining distance
# by consuming a waypoint

waypoints = points.each_char.tally
total_waypoints = points.size

last_ch = 'r'
dist = 0

while !waypoints.empty?
  # check first if we can skip along same-color waypoint, which is
  # the longest direction we can move if we can choose the waypoint
  num_remaining_same = waypoints.fetch(last_ch, 0)
  if num_remaining_same > 0
    dist += 6 * num_remaining_same
    waypoints.delete(last_ch)
    next
  end

  # must change color, find the maximum remaining distance we can travel from
  # the current position
  avail_points = waypoints.select { |w, count| count > 0 }
  avail_dists  = avail_points.transform_values { |_, k| dist_between(last_ch, k) }
  chosen_ch    = avail_dists.each_key.max_by? { |k| avail_dists[k] }
  if chosen_ch.nil?
    raise "wtf"
  end

# puts "Choosing to go from #{last_ch} to #{chosen_ch}"
  dist += avail_dists[chosen_ch]
  last_ch = chosen_ch
  waypoints[chosen_ch] = waypoints[chosen_ch] - 1
  if waypoints[chosen_ch] == 0
    waypoints.delete(chosen_ch)
  end
end

puts "#{dist}"
