--!strict
-- Two illustrated 256 px tiles in storefront/paid-pets/finishes/RewardTokens.png.
local React = require(game.ReplicatedStorage.Packages.React)
local ShopRewardArt = {}

function ShopRewardArt.icon(kind: string, x: number, y: number, w: number, h: number)
	return React.createElement("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		Image = "rbxassetid://82918406093399",
		ImageRectSize = Vector2.new(256, 256),
		ImageRectOffset = Vector2.new(if kind == "Cash" then 256 else 0, 0),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
	})
end

return ShopRewardArt
