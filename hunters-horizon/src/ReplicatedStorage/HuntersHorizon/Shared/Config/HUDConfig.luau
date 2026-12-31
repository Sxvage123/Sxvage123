--!strict
-- HUDConfig: colors, sizes and visual-effect switches.

local HUDConfig = {
	Colors = table.freeze({
		Background = Color3.fromHex("#101318"),
		SecondaryBackground = Color3.fromHex("#191E26"),
		PanelBorder = Color3.fromHex("#343C49"),
		PrimaryText = Color3.fromHex("#F2F4F8"),
		SecondaryText = Color3.fromHex("#A4ADBA"),
		GoldAccent = Color3.fromHex("#E5B85A"),

		HealthPrimary = Color3.fromHex("#D94852"),
		HealthHighlight = Color3.fromHex("#FF737D"),
		StaminaPrimary = Color3.fromHex("#28B887"),
		StaminaHighlight = Color3.fromHex("#65E6B5"),

		Warning = Color3.fromHex("#FFAE42"),
		Critical = Color3.fromHex("#FF4848"),
	}),

	Fonts = table.freeze({
		Regular = Enum.Font.GothamMedium,
		Bold = Enum.Font.GothamBold,
	}),

	Layout = table.freeze({
		ReferenceResolution = Vector2.new(1920, 1080),
		PanelWidth = 340,
		PanelPadding = 16,
		HealthBarHeight = 18,
		StaminaBarHeight = 13,
		BarSpacing = 9,
		CornerRadius = 5,
		ScreenMargin = 28,
		-- Smallest and largest automatic interface scale.
		MinimumScale = 0.8,
		MaximumScale = 1.25,
		-- On touch screens the panel uses up to this fraction of the width.
		TouchPanelWidthFraction = 0.4,
		TouchMinimumScale = 0.66,
		TouchMaximumScale = 1.1,
		TouchScreenMargin = 10,
	}),

	Bars = table.freeze({
		-- Higher numbers make the bars follow their value faster.
		FillResponse = 16,
		TrailResponse = 4,
		TrailDelay = 0.4,
		PulseSpeed = 5,
		PulseStrength = 0.35,
	}),

	Reticle = table.freeze({
		Size = 26,
		HealthBarWidth = 120,
	}),

	TreeHopIndicator = table.freeze({
		Size = 22,
		FollowResponse = 18,
		FadeResponse = 14,
	}),

	Touch = table.freeze({
		-- Sizes are fractions of the Roblox jump button.
		ButtonScale = 0.72,
		SmallButtonScale = 0.56,
		MinimumButtonSize = 40,
		-- Used only when the Roblox jump button does not exist.
		FallbackJumpButtonSize = 80,
	}),

	Effects = table.freeze({
		EnableMovementEffects = true,
		EnableCameraRoll = true,
		EnableFOVEffects = true,
		ReducedEffects = false,
	}),
}

return table.freeze(HUDConfig)
