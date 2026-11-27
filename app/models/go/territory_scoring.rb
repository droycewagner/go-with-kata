# Territory scoring with seki and false-eye detection, given which stones are
# dead. A Ruby port of goscorer by lightvector (https://github.com/lightvector/goscorer,
# python/goscorer.py). It deliberately mirrors the original's structure and
# names so the two can be compared side by side; see the original for more
# commentary. `bin/rails crosscheck:scoring` compares this port with it.
#
# Copyright 2024 David J Wu ("lightvector").
#
# Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
# associated documentation files (the "Software"), to deal in the Software without restriction,
# including without limitation the rights to use, copy, modify, merge, publish, distribute,
# sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all copies or
# substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
# NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
# DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
module Go
  class TerritoryScoring
    EMPTY = 0
    BLACK = 1
    WHITE = 2

    # How one point should be scored. is_territory_for is the main output:
    # territory (including under dead stones, but not the dead stones themselves).
    LocScore = Struct.new(:is_territory_for, :belongs_to_seki_group, :is_false_eye,
      :is_unscorable_false_eye, :is_dame, :eye_value, keyword_init: true)

    RegionInfo = Struct.new(:region_id, :color, :region_and_dame, :eyes, keyword_init: true)
    ChainInfo = Struct.new(:chain_id, :region_id, :color, :points, :neighbors, :adjacents,
      :liberties, :is_marked_dead, keyword_init: true)
    MacroChainInfo = Struct.new(:macrochain_id, :region_id, :color, :points, :chains,
      :eye_neighbors_from, keyword_init: true)
    EyeInfo = Struct.new(:pla, :region_id, :eye_id, :potential_points, :real_points,
      :macrochain_neighbors_from, :is_loose, :eye_value, keyword_init: true)
    EyePointInfo = Struct.new(:adj_points, :adj_eye_points, :num_empty_adj_points,
      :num_empty_adj_false_points, :num_empty_adj_eye_points, :num_opp_adj_false_points,
      :is_false_eye_poke, :num_moves_to_block, keyword_init: true)

    CONNECTION_PATTERNS = [
      [ "pp", "@e", "pe" ],
      [ "ep?", "e@e", "ep?" ],
      [ "pee", "e@p", "pee" ],
      [ "?e?", "p@p", "xxx" ],
      [ "pp", "@e", "xx" ],
      [ "ep?", "e@e", "xxx" ]
    ].freeze

    ORIENTATIONS = [
      [ 1, 0, 0, 1 ], [ -1, 0, 0, 1 ], [ 1, 0, 0, -1 ], [ -1, 0, 0, -1 ],
      [ 0, 1, 1, 0 ], [ 0, -1, 1, 0 ], [ 0, 1, -1, 0 ], [ 0, -1, -1, 0 ]
    ].freeze

    # stones[y][x] is EMPTY, BLACK or WHITE; marked_dead[y][x] is true for dead
    # stones. Returns a grid of LocScore.
    def self.call(stones, marked_dead, score_false_eyes: false)
      new(stones, marked_dead, score_false_eyes).territory_scoring
    end

    def initialize(stones, marked_dead, score_false_eyes)
      @stones = stones
      @marked_dead = marked_dead
      @score_false_eyes = score_false_eyes
      @ysize = stones.size
      @xsize = stones[0].size

      unless stones.all? { |row| row.size == @xsize && row.all? { |v| [ EMPTY, BLACK, WHITE ].include?(v) } } &&
          marked_dead.size == @ysize && marked_dead.all? { |row| row.size == @xsize }
        raise ArgumentError, "stones and marked_dead must be same-sized grids"
      end
    end

    def territory_scoring
      # Points where reachability should not be pathed through by the opponent.
      connection_blocks = make_array(EMPTY)
      mark_connection_blocks(connection_blocks)

      # Is there a path from here to a living stone of the color that doesn't
      # contain a living stone of the opponent?
      strict_reaches_black = make_array(false)
      strict_reaches_white = make_array(false)
      mark_reachability(nil, strict_reaches_black, strict_reaches_white)

      # The same, but also not passing through a connection block.
      reaches_black = make_array(false)
      reaches_white = make_array(false)
      mark_reachability(connection_blocks, reaches_black, reaches_white)

      region_ids = make_array(-1)
      region_infos_by_id = {}
      mark_regions(connection_blocks, reaches_black, reaches_white, region_ids, region_infos_by_id)

      chain_ids = make_array(-1)
      chain_infos_by_id = {}
      mark_chains(region_ids, chain_ids, chain_infos_by_id)

      macrochain_ids = make_array(-1)
      macrochain_infos_by_id = {}
      mark_macrochains(connection_blocks, region_ids, chain_ids, chain_infos_by_id,
        macrochain_ids, macrochain_infos_by_id)

      eye_ids = make_array(-1)
      eye_infos_by_id = {}
      mark_potential_eyes(strict_reaches_black, strict_reaches_white, region_ids, region_infos_by_id,
        macrochain_ids, macrochain_infos_by_id, eye_ids, eye_infos_by_id)

      # First pass while all eye values are 0: false eye points for life and death.
      is_false_eye_point = make_array(false)
      mark_false_eye_points(region_ids, macrochain_infos_by_id, eye_infos_by_id, is_false_eye_point)

      mark_eye_values(region_ids, chain_ids, chain_infos_by_id, is_false_eye_point, eye_infos_by_id)

      # Second pass with real eye values: the unscorable false eye points.
      is_unscorable_false_eye_point = make_array(false)
      mark_false_eye_points(region_ids, macrochain_infos_by_id, eye_infos_by_id, is_unscorable_false_eye_point)

      scoring = Array.new(@ysize) do
        Array.new(@xsize) do
          LocScore.new(is_territory_for: EMPTY, belongs_to_seki_group: EMPTY, is_false_eye: false,
            is_unscorable_false_eye: false, is_dame: false, eye_value: 0)
        end
      end
      mark_scoring(strict_reaches_black, strict_reaches_white, region_ids, region_infos_by_id,
        chain_ids, chain_infos_by_id, is_false_eye_point, eye_ids, eye_infos_by_id,
        is_unscorable_false_eye_point, scoring)
      scoring
    end

    private

    def get_opp(pla) = 3 - pla

    def make_array(value) = Array.new(@ysize) { Array.new(@xsize, value) }

    def on_board?(y, x) = y >= 0 && x >= 0 && y < @ysize && x < @xsize

    def on_border?(y, x) = y == 0 || x == 0 || y == @ysize - 1 || x == @xsize - 1

    def adjacent?(y1, x1, y2, x2)
      (y1 == y2 && (x1 == x2 + 1 || x1 == x2 - 1)) || (x1 == x2 && (y1 == y2 + 1 || y1 == y2 - 1))
    end

    def adjacents(y, x) = [ [ y - 1, x ], [ y + 1, x ], [ y, x - 1 ], [ y, x + 1 ] ]

    def living?(y, x, color) = @stones[y][x] == color && !@marked_dead[y][x]

    def mark_connection_blocks(connection_blocks)
      [ BLACK, WHITE ].each do |pla|
        opp = get_opp(pla)
        ORIENTATIONS.each do |pdydy, pdydx, pdxdy, pdxdx|
          CONNECTION_PATTERNS.each do |pattern|
            pylen = pattern.size
            pxlen = pattern[0].size
            is_edge_pattern = pattern[pylen - 1].include?("x")
            pylen -= 1 if is_edge_pattern # The edge is checked specially

            y_range = (0...@ysize).to_a
            x_range = (0...@xsize).to_a
            if is_edge_pattern
              if pdydy == -1 then y_range = [ pattern.size - 2 ]
              elsif pdydy == 1 then y_range = [ @ysize - (pattern.size - 1) ]
              elsif pdxdy == -1 then x_range = [ pattern.size - 2 ]
              elsif pdxdy == 1 then x_range = [ @xsize - (pattern.size - 1) ]
              end
            end

            y_range.each do |y|
              x_range.each do |x|
                target = ->(pdy, pdx) { [ y + pdydy * pdy + pdxdy * pdx, x + pdydx * pdy + pdxdx * pdx ] }

                next unless on_board?(*target.call(pylen - 1, pxlen - 1))
                next unless on_board?(y, x)

                atloc = nil
                mismatch = false
                (0...pylen).each do |pdy|
                  (0...pxlen).each do |pdx|
                    c = pattern[pdy][pdx]
                    next if c == "?"

                    ty, tx = target.call(pdy, pdx)
                    case c
                    when "p" # Living player
                      unless living?(ty, tx, pla)
                        mismatch = true
                        break
                      end
                    when "e" # Empty or living player or dead opponent
                      if @stones[ty][tx] != EMPTY && !living?(ty, tx, pla) &&
                          !(@stones[ty][tx] == opp && @marked_dead[ty][tx])
                        mismatch = true
                        break
                      end
                    when "@" # Empty, and the special point
                      if @stones[ty][tx] != EMPTY
                        mismatch = true
                        break
                      end
                      atloc = [ ty, tx ]
                    else
                      raise "unexpected pattern character #{c}"
                    end
                  end
                  break if mismatch
                end

                next if mismatch

                ty, tx = atloc
                connection_blocks[ty][tx] = pla
              end
            end
          end
        end
      end
    end

    def mark_reachability(connection_blocks, reaches_black, reaches_white)
      @ysize.times do |y|
        @xsize.times do |x|
          fill_reach(y, x, reaches_black, BLACK, connection_blocks) if living?(y, x, BLACK)
          fill_reach(y, x, reaches_white, WHITE, connection_blocks) if living?(y, x, WHITE)
        end
      end
    end

    # Recursively walk and fill non-pla areas, going through dead stones.
    def fill_reach(y, x, reaches_pla, pla, connection_blocks)
      return unless on_board?(y, x)
      return if reaches_pla[y][x]
      return if living?(y, x, get_opp(pla))

      reaches_pla[y][x] = true

      # Connection block spots might be reachable, but stop further propagation
      return if connection_blocks && connection_blocks[y][x] == get_opp(pla)

      adjacents(y, x).each { |ay, ax| fill_reach(ay, ax, reaches_pla, pla, connection_blocks) }
    end

    def mark_regions(connection_blocks, reaches_black, reaches_white, region_ids, region_infos_by_id)
      # Fill regions that reach only pla and not opp, passing through anything
      # that's not an opponent living stone or a connection block.
      fill_region = lambda do |y, x, with_id, opp, reaches_pla, reaches_opp, visited|
        next unless on_board?(y, x)
        next if visited[y][x]
        next if region_ids[y][x] != -1
        next if living?(y, x, opp)

        visited[y][x] = true
        region_infos_by_id[with_id].region_and_dame << [ y, x ]
        region_ids[y][x] = with_id if reaches_pla[y][x] && !reaches_opp[y][x]

        next if connection_blocks[y][x] == opp

        adjacents(y, x).each do |ay, ax|
          fill_region.call(ay, ax, with_id, opp, reaches_pla, reaches_opp, visited)
        end
      end

      next_region_id = 0
      @ysize.times do |y|
        @xsize.times do |x|
          if reaches_black[y][x] && !reaches_white[y][x] && region_ids[y][x] == -1
            region_id = next_region_id
            next_region_id += 1
            region_infos_by_id[region_id] = RegionInfo.new(region_id: region_id, color: BLACK,
              region_and_dame: Set.new, eyes: Set.new)
            fill_region.call(y, x, region_id, WHITE, reaches_black, reaches_white, make_array(false))
          end
          if reaches_white[y][x] && !reaches_black[y][x] && region_ids[y][x] == -1
            region_id = next_region_id
            next_region_id += 1
            region_infos_by_id[region_id] = RegionInfo.new(region_id: region_id, color: WHITE,
              region_and_dame: Set.new, eyes: Set.new)
            fill_region.call(y, x, region_id, BLACK, reaches_white, reaches_black, make_array(false))
          end
        end
      end
    end

    def mark_chains(region_ids, chain_ids, chain_infos_by_id)
      # Fill contiguous areas of the same color and liveness, accumulating properties.
      fill_chain = lambda do |y, x, with_id, color, is_marked_dead|
        next unless on_board?(y, x)
        next if chain_ids[y][x] == with_id

        info = chain_infos_by_id[with_id]
        if chain_ids[y][x] != -1
          other_id = chain_ids[y][x]
          chain_infos_by_id[other_id].neighbors << with_id
          info.neighbors << other_id
          info.adjacents << [ y, x ]
          info.liberties << [ y, x ] if @stones[y][x] == EMPTY
          next
        end
        if @stones[y][x] != color || @marked_dead[y][x] != is_marked_dead
          info.adjacents << [ y, x ]
          info.liberties << [ y, x ] if @stones[y][x] == EMPTY
          next
        end

        chain_ids[y][x] = with_id
        info.points << [ y, x ]
        # A chain that seems to belong to more than one region gets region -1.
        info.region_id = -1 if info.region_id != region_ids[y][x]
        raise "chain spans regions" unless color == EMPTY || region_ids[y][x] == info.region_id

        adjacents(y, x).each { |ay, ax| fill_chain.call(ay, ax, with_id, color, is_marked_dead) }
      end

      next_chain_id = 0
      @ysize.times do |y|
        @xsize.times do |x|
          next unless chain_ids[y][x] == -1

          chain_id = next_chain_id
          next_chain_id += 1
          color = @stones[y][x]
          is_marked_dead = @marked_dead[y][x]
          chain_infos_by_id[chain_id] = ChainInfo.new(chain_id: chain_id, region_id: region_ids[y][x],
            color: color, points: [], neighbors: Set.new, adjacents: Set.new, liberties: Set.new,
            is_marked_dead: is_marked_dead)
          raise "living stone outside any region" unless is_marked_dead || color == EMPTY || region_ids[y][x] != -1

          fill_chain.call(y, x, chain_id, color, is_marked_dead)
        end
      end
    end

    # Maximal unions of living chains, joined through regionless space that
    # isn't connection-blocked.
    def mark_macrochains(connection_blocks, region_ids, chain_ids, chain_infos_by_id,
      macrochain_ids, macrochain_infos_by_id)
      next_macrochain_id = 0

      [ BLACK, WHITE ].each do |pla|
        opp = get_opp(pla)
        chains_handled = Set.new
        visited = make_array(false)

        chain_infos_by_id.each do |chain_id, chain_info|
          next if chains_handled.include?(chain_id)
          next unless chain_info.color == pla && !chain_info.is_marked_dead

          region_id = chain_info.region_id
          raise "living chain outside any region" if region_id == -1

          macrochain_id = next_macrochain_id
          next_macrochain_id += 1
          points = []
          chains = Set.new

          walk_and_accumulate = lambda do |y, x|
            next unless on_board?(y, x)
            next if visited[y][x]

            visited[y][x] = true
            should_recurse = false
            if living?(y, x, pla)
              macrochain_ids[y][x] = macrochain_id
              points << [ y, x ]
              unless chains.include?(chain_ids[y][x])
                chains << chain_ids[y][x]
                chains_handled << chain_ids[y][x]
              end
              should_recurse = true # Walk through player chains
            elsif region_ids[y][x] == -1 && connection_blocks[y][x] != opp
              should_recurse = true # Walk through regionless unblocked space
            end

            adjacents(y, x).each { |ay, ax| walk_and_accumulate.call(ay, ax) } if should_recurse
          end

          walk_and_accumulate.call(*chain_info.points[0])

          macrochain_infos_by_id[macrochain_id] = MacroChainInfo.new(macrochain_id: macrochain_id,
            region_id: region_id, color: pla, points: points, chains: chains, eye_neighbors_from: {})
        end
      end
    end

    def mark_potential_eyes(strict_reaches_black, strict_reaches_white, region_ids, region_infos_by_id,
      macrochain_ids, macrochain_infos_by_id, eye_ids, eye_infos_by_id)
      next_eye_id = 0
      visited = make_array(false)

      @ysize.times do |y|
        @xsize.times do |x|
          next if visited[y][x]
          next if eye_ids[y][x] != -1
          next if @stones[y][x] != EMPTY && !@marked_dead[y][x]

          region_id = region_ids[y][x]
          next if region_id == -1

          pla = region_infos_by_id[region_id].color
          is_loose = strict_reaches_white[y][x] && strict_reaches_black[y][x]
          eye_id = next_eye_id
          next_eye_id += 1

          # Accumulate the empty or marked-dead points within the region.
          potential_points = Set.new
          macrochain_neighbors_from = {}
          acc_region = lambda do |ay, ax, prevy, prevx|
            next unless on_board?(ay, ax)
            next if visited[ay][ax]
            next if region_ids[ay][ax] != region_id

            if macrochain_ids[ay][ax] != -1
              macrochain_id = macrochain_ids[ay][ax]
              (macrochain_neighbors_from[macrochain_id] ||= Set.new) << [ prevy, prevx ]
              (macrochain_infos_by_id[macrochain_id].eye_neighbors_from[eye_id] ||= Set.new) << [ ay, ax ]
            end
            next if @stones[ay][ax] != EMPTY && !@marked_dead[ay][ax]

            visited[ay][ax] = true
            eye_ids[ay][ax] = eye_id
            potential_points << [ ay, ax ]
            adjacents(ay, ax).each { |by, bx| acc_region.call(by, bx, ay, ax) }
          end

          raise "eye starts on a macrochain" unless macrochain_ids[y][x] == -1

          acc_region.call(y, x, 10000, 10000)

          eye_infos_by_id[eye_id] = EyeInfo.new(pla: pla, region_id: region_id, eye_id: eye_id,
            potential_points: potential_points, real_points: Set.new,
            macrochain_neighbors_from: macrochain_neighbors_from, is_loose: is_loose, eye_value: 0)
          region_infos_by_id[region_id].eyes << eye_id
        end
      end
    end

    # A point within a potential eye is a false eye point if some macrochain
    # bordering it can't reach another border of that eye except through the
    # point itself. It's additionally an unscorable false eye point if that
    # macrochain doesn't reach a real point of any eye with value >= 1; called
    # while all eye values are 0, this finds the life-and-death false eyes.
    def mark_false_eye_points(region_ids, macrochain_infos_by_id, eye_infos_by_id, is_false_eye_point)
      eye_infos_by_id.each do |orig_eye_id, orig_eye_info|
        orig_eye_info.macrochain_neighbors_from.each do |orig_macrochain_id, neighbors_from_eye_points|
          neighbors_from_eye_points.each do |ey, ex|
            # Can't be false if adjacent to more than one other point within the eye.
            same_eye_adj_count = adjacents(ey, ex).count { |point| orig_eye_info.potential_points.include?(point) }
            next if same_eye_adj_count > 1

            reaching_sides = Set.new
            visited_macro = Set.new
            visited_other_eyes = Set.new
            visited_orig_eye_points = Set[[ ey, ex ]]

            # How many sides we need to reach for it NOT to be false: not off
            # the board, and not out of the region entirely (loose eyes).
            target_side_count = adjacents(ey, ex).count do |y, x|
              on_board?(y, x) && region_ids[y][x] == orig_eye_info.region_id
            end

            search = lambda do |macrochain_id|
              return false if visited_macro.include?(macrochain_id)

              visited_macro << macrochain_id
              macrochain_info = macrochain_infos_by_id[macrochain_id]
              macrochain_info.eye_neighbors_from.each do |eye_id, neighbors_from_macro_points|
                next if visited_other_eyes.include?(eye_id)

                if eye_id == orig_eye_id
                  eye_info = eye_infos_by_id[eye_id]
                  neighbors_from_macro_points.each do |y, x|
                    reaching_sides << [ y, x ] if adjacent?(y, x, ey, ex)
                  end
                  return true if reaching_sides.size >= target_side_count

                  # Reached the original eye at other points: propagate through
                  # them, excluding the point being tested.
                  points_reached = find_recursively_adjacent_points(eye_info.potential_points,
                    eye_info.macrochain_neighbors_from[macrochain_id], visited_orig_eye_points)
                  next if points_reached.empty?

                  visited_orig_eye_points.merge(points_reached)

                  # Reaches a real point of the same eye with positive eye value?
                  if eye_info.eye_value > 0 && points_reached.any? { |point| eye_info.real_points.include?(point) }
                    return true
                  end

                  points_reached.each { |y, x| reaching_sides << [ y, x ] if adjacent?(y, x, ey, ex) }
                  return true if reaching_sides.size >= target_side_count

                  # Recurse through macrochains adjacent to any of those points.
                  eye_info.macrochain_neighbors_from.each do |next_macrochain_id, from_eye_points|
                    if from_eye_points.any? { |point| points_reached.include?(point) } && search.call(next_macrochain_id)
                      return true
                    end
                  end
                else
                  visited_other_eyes << eye_id
                  eye_info = eye_infos_by_id[eye_id]
                  return true if eye_info.eye_value > 0

                  eye_info.macrochain_neighbors_from.each_key do |next_macrochain_id|
                    return true if search.call(next_macrochain_id)
                  end
                end
              end
              false
            end

            is_false_eye_point[ey][ex] = true unless search.call(orig_macrochain_id)
          end
        end
      end
    end

    def find_recursively_adjacent_points(within_set, from_points, excluding_points)
      expanded = Set.new
      queue = from_points.to_a
      i = 0
      while i < queue.size
        point = queue[i]
        i += 1
        next if excluding_points.include?(point) || expanded.include?(point) || !within_set.include?(point)

        expanded << point
        queue.concat(adjacents(*point))
      end
      expanded
    end

    # The connected pieces of `points` after deleting `points_to_delete`.
    def get_pieces(points, points_to_delete)
      used_points = Set.new
      floodfill = lambda do |point, piece|
        next if used_points.include?(point) || points_to_delete.include?(point)

        used_points << point
        piece << point
        adjacents(*point).each { |adjacent| floodfill.call(adjacent, piece) if points.include?(adjacent) }
      end

      points.filter_map do |point|
        next if used_points.include?(point)

        piece = Set.new
        floodfill.call(point, piece)
        piece unless piece.empty?
      end
    end

    def pseudolegal?(chain_ids, chain_infos_by_id, y, x, pla)
      return false if @stones[y][x] != EMPTY

      opp = get_opp(pla)
      adjacents(y, x).each do |ay, ax|
        next unless on_board?(ay, ax)
        return true if @stones[ay][ax] != opp
        return true if chain_infos_by_id[chain_ids[ay][ax]].liberties.size <= 1
      end
      false
    end

    def count_adjacents_in(y, x, points) = adjacents(y, x).count { |a| points.include?(a) }

    def mark_eye_values(region_ids, chain_ids, chain_infos_by_id, is_false_eye_point, eye_infos_by_id)
      eye_infos_by_id.each_value do |eye_info|
        pla = eye_info.pla
        opp = get_opp(pla)

        # Fill in the real points of the eye and accumulate stats about them.
        info_by_point = {}
        eye_info.potential_points.each do |y, x|
          next if is_false_eye_point[y][x]

          eye_info.real_points << [ y, x ]
          info_by_point[[ y, x ]] = EyePointInfo.new(adj_points: [], adj_eye_points: [],
            num_empty_adj_points: 0, num_empty_adj_false_points: 0, num_empty_adj_eye_points: 0,
            num_opp_adj_false_points: 0, is_false_eye_poke: false, num_moves_to_block: 0)
        end
        real_points = eye_info.real_points

        real_points.each do |y, x|
          info = info_by_point[[ y, x ]]
          adjacents(y, x).each do |ay, ax|
            next unless on_board?(ay, ax)

            info.adj_points << [ ay, ax ]
            info.adj_eye_points << [ ay, ax ] if real_points.include?([ ay, ax ])
          end
        end

        real_points.each do |y, x|
          info = info_by_point[[ y, x ]]
          info.adj_points.each do |ay, ax|
            info.num_empty_adj_points += 1 if @stones[ay][ax] == EMPTY
            info.num_empty_adj_eye_points += 1 if @stones[ay][ax] == EMPTY && real_points.include?([ ay, ax ])
            info.num_empty_adj_false_points += 1 if @stones[ay][ax] == EMPTY && is_false_eye_point[ay][ax]
            info.num_opp_adj_false_points += 1 if @stones[ay][ax] == opp && is_false_eye_point[ay][ax]
          end

          info.is_false_eye_poke = true if info.num_opp_adj_false_points > 0 && @stones[y][x] == opp
          info.is_false_eye_poke = true if info.num_empty_adj_false_points >= 2 && @stones[y][x] == opp # miai
        end

        real_points.each do |y, x|
          info = info_by_point[[ y, x ]]
          info.num_moves_to_block = 0
          info.adj_points.each do |ay, ax|
            adj = info_by_point[[ ay, ax ]]
            block = 0
            block = 1 if @stones[ay][ax] == EMPTY && !real_points.include?([ ay, ax ])
            block = 1 if @stones[ay][ax] == EMPTY && adj && adj.num_opp_adj_false_points >= 1
            block = 1 if @stones[ay][ax] == opp && adj && adj.num_empty_adj_false_points >= 1
            block = 1000 if @stones[ay][ax] == opp && is_false_eye_point[ay][ax]
            block = 1000 if @stones[ay][ax] == opp && adj && adj.is_false_eye_poke
            info.num_moves_to_block += block
          end
        end

        count = ->(&predicate) { real_points.count { |y, x| predicate.call(y, x) } }
        info_at = ->(y, x) { info_by_point[[ y, x ]] }

        # Heuristic eye value; rare failures should be fixable by playing more
        # dame or connecting false eye shapes.
        eye_value = 0
        # A point that can be blocked off in one move or less: at least one eye.
        eye_value = 1 if count.call { |y, x| info_at.call(y, x).num_moves_to_block <= 1 } >= 1

        # A playable interior bottleneck leaving N pieces that each have a
        # point with <= 0 moves to block: N eyes.
        real_points.each do |point_to_delete|
          dy, dx = point_to_delete
          next unless pseudolegal?(chain_ids, chain_infos_by_id, dy, dx, pla)

          pieces = get_pieces(real_points, Set[point_to_delete])
          next if pieces.size < 2

          # Pieces get -1 moves to block if the bottleneck was the only reason.
          should_bonus = info_by_point[point_to_delete].num_opp_adj_false_points == 1

          num_definite_eye_pieces = pieces.count do |piece|
            piece.any? do |point|
              info_by_point[point].num_moves_to_block <= 0 ||
                (should_bonus && info_by_point[point].num_moves_to_block <= 1)
            end
          end
          eye_value = [ eye_value, num_definite_eye_pieces ].max
        end

        # 1 eye for at least 5 dead stones inside, 2 for at least 8.
        marked_dead_count = count.call { |y, x| @stones[y][x] == opp && @marked_dead[y][x] }
        eye_value = [ eye_value, 1 ].max if marked_dead_count >= 5
        eye_value = [ eye_value, 2 ].max if marked_dead_count >= 8

        # 2 eyes if size minus weaknesses (severe ones twice) minus opponent
        # stones on degree >= 2 points is at least 6.
        if eye_value < 2 &&
            real_points.size -
              count.call { |y, x| info_at.call(y, x).num_moves_to_block >= 1 } -
              count.call { |y, x| info_at.call(y, x).num_moves_to_block >= 2 } -
              count.call { |y, x| @stones[y][x] == opp && info_at.call(y, x).adj_eye_points.size >= 2 } >= 6
          eye_value = [ eye_value, 2 ].max
        end

        # 2 eyes if there are many empty degree 3 or 4 points inside.
        if eye_value < 2 &&
            count.call { |y, x| @stones[y][x] == EMPTY && info_at.call(y, x).adj_eye_points.size >= 4 } +
              count.call { |y, x| @stones[y][x] == EMPTY && info_at.call(y, x).adj_eye_points.size >= 3 } >= 6
          eye_value = [ eye_value, 2 ].max
        end

        # 2 eyes if two adjacent degree >= 3 points (one playable and not on
        # the border, the other empty or with another empty eye neighbor) split
        # the space into pieces that each have a point with 0 moves to block,
        # one piece with two such points (two such pieces if the other point
        # wasn't empty).
        if eye_value < 2
          real_points.each do |point_to_delete|
            dy, dx = point_to_delete
            next if @stones[dy][dx] != EMPTY
            next if on_border?(dy, dx)
            next unless pseudolegal?(chain_ids, chain_infos_by_id, dy, dx, pla)

            info1 = info_by_point[point_to_delete]
            next if info1.num_moves_to_block > 1 || info1.adj_eye_points.size < 3

            info1.adj_eye_points.each do |adjacent|
              info2 = info_by_point[adjacent]
              next if info2.adj_eye_points.size < 3
              next if info2.num_moves_to_block > 1

              dy2, dx2 = adjacent
              next if @stones[dy2][dx2] != EMPTY && info2.num_empty_adj_eye_points <= 1

              pieces = get_pieces(real_points, Set[point_to_delete, adjacent])
              next if pieces.size < 2

              num_definite_eye_pieces = 0
              num_double_definite_eye_pieces = 0
              pieces.each do |piece|
                num_zero_moves_to_block = 0
                piece.each do |point|
                  if info_by_point[point].num_moves_to_block <= 0
                    num_zero_moves_to_block += 1
                    break if num_zero_moves_to_block >= 2
                  end
                end
                num_definite_eye_pieces += 1 if num_zero_moves_to_block >= 1
                num_double_definite_eye_pieces += 1 if num_zero_moves_to_block >= 2
              end

              if num_definite_eye_pieces >= 2 && num_double_definite_eye_pieces >= 1 &&
                  (@stones[dy2][dx2] == EMPTY || num_double_definite_eye_pieces >= 2)
                eye_value = [ eye_value, 2 ].max
                break
              end
            end

            break if eye_value >= 2
          end
        end

        # No splittable points because of dead opponent stones, but those
        # stones would capture into a living shape.
        if eye_value < 2
          dead_opps_in_eye = Set.new
          unplayable_in_eye = []
          real_points.each do |point|
            dy, dx = point
            if @stones[dy][dx] == opp && @marked_dead[dy][dx]
              dead_opps_in_eye << point
            elsif !pseudolegal?(chain_ids, chain_infos_by_id, dy, dx, pla)
              unplayable_in_eye << point
            end
          end

          unless dead_opps_in_eye.empty?
            # Penalty for each dead opponent stone lodged in a false eye point.
            num_throwins = eye_info.potential_points.count { |y, x| @stones[y][x] == opp && is_false_eye_point[y][x] }

            # The opponent can omit any single unplayable spot, or none.
            possible_omissions = unplayable_in_eye + [ nil ]

            all_good_for_defender = possible_omissions.all? do |omitted|
              remaining_shape = dead_opps_in_eye.dup
              unplayable_in_eye.each { |point| remaining_shape << point if point != omitted }

              initial_piece_count = get_pieces(remaining_shape, Set.new).size
              num_bottlenecks = 0
              num_non_bottlenecks_high_degree = 0
              remaining_shape.each do |point_to_delete|
                if get_pieces(remaining_shape, Set[point_to_delete]).size > initial_piece_count
                  num_bottlenecks += 1
                elsif count_adjacents_in(*point_to_delete, remaining_shape) >= 3
                  num_non_bottlenecks_high_degree += 1
                end
              end

              # A 7-point eye is always good for the defender unless weakened.
              bonus = remaining_shape.size >= 7 ? 1 : 0

              initial_piece_count - num_throwins + (num_bottlenecks + num_non_bottlenecks_high_degree + bonus) / 2 >= 2
            end
            eye_value = 2 if all_good_for_defender
          end
        end

        eye_info.eye_value = [ eye_value, 2 ].min
      end
    end

    def mark_scoring(strict_reaches_black, strict_reaches_white, region_ids, region_infos_by_id,
      chain_ids, chain_infos_by_id, is_false_eye_point, eye_ids, eye_infos_by_id,
      is_unscorable_false_eye_point, scoring)
      # Also avoid scoring points next to false eye points occupied by single
      # dead opponent throw-ins.
      extra_black_unscoreable_points = Set.new
      extra_white_unscoreable_points = Set.new
      @ysize.times do |y|
        @xsize.times do |x|
          next unless is_unscorable_false_eye_point[y][x] && @stones[y][x] != EMPTY && @marked_dead[y][x]

          target = @stones[y][x] == WHITE ? extra_black_unscoreable_points : extra_white_unscoreable_points
          adjacents(y, x).each { |point| target << point }
        end
      end

      @ysize.times do |y|
        @xsize.times do |x|
          s = scoring[y][x]
          region_id = region_ids[y][x]
          if region_id == -1
            s.is_dame = true
            next
          end

          region_info = region_infos_by_id[region_id]
          color = region_info.color
          total_eyes = region_info.eyes.sum { |eye_id| eye_infos_by_id[eye_id].eye_value }
          s.belongs_to_seki_group = region_info.color if total_eyes <= 1

          s.is_false_eye = true if is_false_eye_point[y][x]
          s.is_unscorable_false_eye = true if is_unscorable_false_eye_point[y][x]
          if (@stones[y][x] == EMPTY || @marked_dead[y][x]) &&
              ((color == BLACK && extra_black_unscoreable_points.include?([ y, x ])) ||
               (color == WHITE && extra_white_unscoreable_points.include?([ y, x ])))
            s.is_unscorable_false_eye = true
          end

          s.eye_value = eye_ids[y][x] != -1 ? eye_infos_by_id[eye_ids[y][x]].eye_value : 0

          if (@stones[y][x] != color || @marked_dead[y][x]) &&
              s.belongs_to_seki_group == EMPTY &&
              (@score_false_eyes || !s.is_unscorable_false_eye) &&
              chain_infos_by_id[chain_ids[y][x]].region_id == region_id &&
              !(color == WHITE && strict_reaches_black[y][x]) &&
              !(color == BLACK && strict_reaches_white[y][x])
            s.is_territory_for = color
          end
        end
      end
    end
  end
end
