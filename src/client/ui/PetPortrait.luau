local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local Foil = require(script.Parent.DispatchFoil)
local Print = require(script.Parent.PrintFallback)
local Motion = require(script.Parent.UiMotion)
local Holo = require(script.Parent.PetHolo)
return function(p)
	if p.id == "Pack" then
		local h = math.min(p.h, p.w / Foil.aspect)
		local w = h * Foil.aspect
		return K.frame(p.x + (p.w - w) / 2, p.y + (p.h - h) / 2, w, h, {
			Wrapper = React.createElement(Motion.PackArt, { pack = p.pack, zIndex = 1 }),
		}, { ZIndex = 3 })
	end
	local aspect = if p.tall then Holo.packAspect else Holo.aspect
	local width = math.min(p.w, p.h * aspect)
	local height = width / aspect
	local x, y = p.x + (p.w - width) / 2, p.y + (p.h - height) / 2
	local uri, offset, rect, painted = Holo.front(p.id, p.tall)
	local imageProps = {
		Image = uri or "",
		ImageRectOffset = offset,
		ImageRectSize = rect,
		Position = if p.insideCard then UDim2.fromScale(0, 0) else UDim2.fromOffset(x, y),
		Size = if p.insideCard then UDim2.fromScale(1, 1) else UDim2.fromOffset(width, height),
		BorderSizePixel = 0,
		BackgroundColor3 = K.colors.Deep,
		BackgroundTransparency = if p.insideCard then 1 else 0,
		ZIndex = 3,
	}
	local children = {
		Corner = K.corner(7),
		Sheen = if p.indexFoil then Holo.sheen(7, 0.30, Holo.index(p.id) or 0)
			elseif painted then Holo.sheen(7, 0.56) elseif p.shine then Holo.sheen(7) else nil,
		Lock = if not uri then K.icon("Lock", width * 0.28, height * 0.28, width * 0.44, height * 0.40) else nil,
	}
	if painted then
		local alternate, altOffset, altSize = Holo.atlasFront(p.id, p.tall)
		if alternate and alternate ~= uri then
			return React.createElement(Print.Image, { imageProps = imageProps, fallback = {
				Species = React.createElement("ImageLabel", { Size = UDim2.fromScale(1, 1),
					Image = alternate, ImageRectOffset = altOffset, ImageRectSize = altSize,
					BackgroundColor3 = K.colors.Deep, BorderSizePixel = 0,
				}, { Corner = K.corner(7) }),
			} }, children)
		end
	end
	return React.createElement("ImageLabel", imageProps, children)
end
