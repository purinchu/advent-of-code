def read_lines(fpath : String)
  return File.read_lines(fpath).map &.to_i
end

begin
  vals = read_lines(ARGV[0])
rescue err
  puts "#{err}"
  exit 1
end

# Need the product of the 3 values that occur
# most frequently in the input file

top_3_product = vals.tally
  .to_a  # hash to array
  .sort_by { |val, grp_size| grp_size }
  .last(3)
  .map { |v, _| v }
  .product

puts "#{top_3_product}"
