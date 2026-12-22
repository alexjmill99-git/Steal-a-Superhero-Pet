--!nonstrict
-- One stud of hull edging, then one stud of metal. The short runs
-- butt into the long runs. All dimensions below are local to the slab.
local function inlay(part, model, origin, slab, rail, metal, pitch, width, tint)
	local x, z = slab.Size.X / 2 - 2, slab.Size.Z / 2 - 2
	for _, s in { -1, 1 } do
		part(model, rail, origin * CFrame.new(s * (x + 0.5), 0.06, 0), 1, 0.12, 2 * z, metal)
		part(model, rail, origin * CFrame.new(0, 0.06, s * (z + 0.5)), 2 * x + 2, 0.12, 1, metal)
	end

	-- Reserve rectangles for medallions, lane guides and station markings.
	-- Each longitudinal joint then reserves its own width across every row.
	local cuts = {}
	local function reserve(cx, cz, halfX, halfZ)
		table.insert(cuts, { cx - halfX, cx + halfX, cz - halfZ, cz + halfZ })
	end
	local function line(at, limit, alongZ)
		local spans = {}
		for _, bounds in cuts do
			local i, j = if alongZ then 1 else 3, if alongZ then 3 else 1
			if at + width / 2 > bounds[i] and at - width / 2 < bounds[i + 1] then
				table.insert(spans, { bounds[j], bounds[j + 1] })
			end
		end
		table.sort(spans, function(a, b)
			return a[1] < b[1]
		end)
		local start = -limit
		local function draw(stop)
			local length = stop - start
			if length < 0.05 then
				return
			end
			local mid = (start + stop) / 2
			local pose = if alongZ then CFrame.new(at, 0.04, mid) else CFrame.new(mid, 0.04, at)
			part(
				model,
				"Joint",
				origin * pose,
				if alongZ then width else length,
				0.08,
				if alongZ then length else width,
				tint
			)
		end
		for _, span in spans do
			draw(math.min(span[1], limit))
			start = math.max(start, span[2])
			if start >= limit then
				return
			end
		end
		draw(limit)
	end
	local function finish()
		local nx, nz = math.floor((x - width / 2) / pitch), math.floor((z - width / 2) / pitch)
		for i = -nx, nx do
			line(i * pitch, z, true)
			reserve(i * pitch, 0, width / 2, z)
		end
		for i = -nz, nz do
			line(i * pitch, x, false)
		end
	end
	return reserve, finish
end
return inlay
