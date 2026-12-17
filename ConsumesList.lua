local addonName = ...
local database
local mainFrame
local addRowFrame
local addRowInput
local addRowQuantityInput
local addRowIcon
local editControls
local modeButton
local minimapIcon
local messageText
local scrollFrame
local contentFrame
local rowPool = {}
local editing = false

local function PrintMessage(message)
	if DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Consumes List|r: " .. message)
	end
end

local function GetItemID(value)
	if type(value) ~= "string" then
		return nil
	end

	value = value:match("^%s*(.-)%s*$")
	local itemID = tonumber(value:match("item:(%d+)")) or tonumber(value)
	if itemID and itemID > 0 then
		return math.floor(itemID)
	end

	if type(GetItemInfo) == "function" then
		local name, link = GetItemInfo(value)
		if name and link and name:lower() == value:lower() then
			return tonumber(link:match("item:(%d+)"))
		end
	end

	local itemAPI = _G.C_Item
	if itemAPI and type(itemAPI.GetItemInfo) == "function" then
		local name, link = itemAPI.GetItemInfo(value)
		if name and link and name:lower() == value:lower() then
			return tonumber(link:match("item:(%d+)"))
		end
	end
end

local function LookupItemInfo(itemID)
	if type(_G.GetItemInfo) == "function" then
		local name, link, _, _, _, _, _, _, _, icon = _G.GetItemInfo(itemID)
		if name then
			return name, link, icon
		end
	end
	local itemAPI = _G.C_Item
	if itemAPI and type(itemAPI.GetItemInfo) == "function" then
		local name, link, _, _, _, _, _, _, _, icon = itemAPI.GetItemInfo(itemID)
		return name, link, icon
	end
end

local function LookupItemInfoByName(itemName)
	if type(_G.GetItemInfo) == "function" then
		local name, link = _G.GetItemInfo(itemName)
		if name then
			return name, link
		end
	end
	local itemAPI = _G.C_Item
	if itemAPI and type(itemAPI.GetItemInfo) == "function" then
		return itemAPI.GetItemInfo(itemName)
	end
end

local function IsValidItemID(itemID)
	if LookupItemInfo(itemID) then
		return true
	end

	local itemAPI = _G.C_Item
	local getItemInfoInstant = itemAPI and itemAPI.GetItemInfoInstant or _G.GetItemInfoInstant
	return type(getItemInfoInstant) == "function"
		and tonumber((getItemInfoInstant(itemID))) == itemID
end

local function RequestItemInfo(itemID)
	local itemAPI = _G.C_Item
	if itemAPI and type(itemAPI.RequestLoadItemDataByID) == "function" then
		itemAPI.RequestLoadItemDataByID(itemID)
	end
end

local function GetItemName(itemID, fallback)
	local name = LookupItemInfo(itemID)
	if name then
		return name
	end
	RequestItemInfo(itemID)
	return fallback or "Nom en chargement..."
end

local function GetItemIconTexture(itemID)
	local itemAPI = _G.C_Item
	if itemAPI and type(itemAPI.GetItemIconByID) == "function" then
		local icon = itemAPI.GetItemIconByID(itemID)
		if icon then
			return icon
		end
	end
	if type(GetItemIcon) == "function" then
		local icon = GetItemIcon(itemID)
		if icon then
			return icon
		end
	end
	local _, _, icon = LookupItemInfo(itemID)
	if icon then
		return icon
	end
	RequestItemInfo(itemID)
	return 134400
end

local function UpdateAddRowIcon()
	if not addRowIcon or not addRowInput then
		return
	end

	local itemID = GetItemID(addRowInput:GetText() or "")
	if itemID and IsValidItemID(itemID) then
		addRowIcon:SetTexture(GetItemIconTexture(itemID))
	else
		addRowIcon:SetTexture(134400)
	end
end

local function GetOwnedCount(itemID)
	local itemAPI = _G.C_Item
	if itemAPI and type(itemAPI.GetItemCount) == "function" then
		local count = itemAPI.GetItemCount(itemID, true)
		if type(count) == "number" then
			return count
		end
	end
	if type(GetItemCount) == "function" then
		local count = GetItemCount(itemID, true)
		if type(count) == "number" then
			return count
		end
	end
	return 0
end

local function HasMissingItems()
	if not database or type(database.items) ~= "table" then
		return false
	end
	for _, entry in ipairs(database.items) do
		local itemID = tonumber(entry.itemID)
		local wanted = tonumber(entry.quantity) or 1
		if itemID and itemID > 0 and wanted > 0 and GetOwnedCount(itemID) < wanted then
			return true
		end
	end
	return false
end

local function UpdateMinimapIcon()
	if not minimapIcon then
		return
	end
	if HasMissingItems() then
		minimapIcon:SetVertexColor(1, 0.15, 0.15)
	else
		minimapIcon:SetVertexColor(1, 1, 1)
	end
end

local function GetAuctionPrice(itemID, itemLink, onPrice)
	local auctionItem = itemLink or itemID
	local auctionMaster = _G.AuctionMaster and _G.AuctionMaster.API
	if auctionMaster and type(auctionMaster.GetLowestPrice) == "function" then
		local price = auctionMaster.GetLowestPrice(auctionItem)
		if type(price) == "number" and price > 0 then
			onPrice(price)
			return
		end
	end

	local auctionator = _G.Auctionator
	local api = auctionator and auctionator.API and auctionator.API.v1
	local function auctionatorMeanPrice(database, dbKeys)
		if not database or type(database.GetMeanPrice) ~= "function" or type(dbKeys) ~= "table" then
			return nil
		end
		local days = 21
		local config = auctionator.Config
		local options = config and config.Options
		if config and type(config.Get) == "function" and options and options.AUCTION_MEAN_DAYS_LIMIT then
			local configuredDays = config.Get(options.AUCTION_MEAN_DAYS_LIMIT)
			if type(configuredDays) == "number" and configuredDays >= 0 then
				days = configuredDays
			end
		end
		for _, dbKey in ipairs(dbKeys) do
			local price = database:GetMeanPrice(dbKey, days)
			if type(price) == "number" and price > 0 then
				return price
			end
		end
	end

	local function useItemIDAndUsualPrice()
		if api and type(api.GetAuctionPriceByItemID) == "function" then
			local price = api.GetAuctionPriceByItemID("ConsumesList", itemID)
			if type(price) == "number" and price > 0 then
				onPrice(price)
				return
			end
		end

		local database = auctionator and auctionator.Database
		local price = auctionatorMeanPrice(database, { tostring(itemID) })
		if price then
			onPrice(price, "mean")
			return
		end

		local usualPrice = auctionMaster and (auctionMaster.GetUsualPrice or auctionMaster.GetMarketPrice)
		if type(usualPrice) == "function" then
			price = usualPrice(auctionItem)
			if type(price) == "number" and price > 0 then
				onPrice(price, "usual")
				return
			end
		end
		onPrice(nil)
	end

	local utilities = auctionator and auctionator.Utilities
	if itemLink and utilities and type(utilities.DBKeyFromLink) == "function" then
		utilities.DBKeyFromLink(itemLink, function(dbKeys)
			local price
			local database = auctionator.Database
			if type(dbKeys) == "table" and database and type(database.GetFirstPrice) == "function" then
				price = database:GetFirstPrice(dbKeys)
			end
			if type(price) == "number" and price > 0 then
				onPrice(price)
			elseif api and type(api.GetAuctionPriceByItemLink) == "function" then
				price = api.GetAuctionPriceByItemLink("ConsumesList", itemLink)
				if type(price) == "number" and price > 0 then
					onPrice(price)
				else
					price = auctionatorMeanPrice(database, dbKeys)
					if price then
						onPrice(price, "mean")
					else
						useItemIDAndUsualPrice()
					end
				end
			else
				price = auctionatorMeanPrice(database, dbKeys)
				if price then
					onPrice(price, "mean")
				else
					useItemIDAndUsualPrice()
				end
			end
		end)
		return
	end

	if itemLink and api and type(api.GetAuctionPriceByItemLink) == "function" then
		local price = api.GetAuctionPriceByItemLink("ConsumesList", itemLink)
		if type(price) == "number" and price > 0 then
			onPrice(price)
			return
		end
	end

	useItemIDAndUsualPrice()
end

local function FormatPrice(price, priceKind)
	if type(price) ~= "number" or price <= 0 then
		return "Prix indisponible"
	end

	local gold = math.floor(price / 10000)
	local silver = math.floor((price % 10000) / 100)
	local priceText = string.format("%d.%02d |TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t", gold, silver)

	local kindLabel = priceKind == "mean" and " (moyenne)"
		or priceKind == "usual" and " (habituel)"
		or ""
	return priceText .. kindLabel
end

local function CreateButton(parent, text, width)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 24)
	button:SetText(text)
	return button
end

local function CreateEditBox(parent)
	return CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
end

local function SearchItemAtAuctionHouse(itemID, itemName)
	local auctionHouseFrame = _G.AuctionHouseFrame
	local legacyAuctionFrame = _G.AuctionFrame
	local auctionHouseOpen = auctionHouseFrame and type(auctionHouseFrame.IsShown) == "function"
		and auctionHouseFrame:IsShown()
		or legacyAuctionFrame and type(legacyAuctionFrame.IsShown) == "function"
			and legacyAuctionFrame:IsShown()
	if not auctionHouseOpen then
		PrintMessage("Ouvrez l'hôtel des ventes, puis cliquez à nouveau sur l'icône de l'objet.")
		return
	end

	local api = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
	local search = api and (api.MultiSearchExact or api.MultiSearch)
	if type(search) ~= "function" then
		PrintMessage("La recherche Auctionator est indisponible.")
		return
	end

	local name = GetItemName(itemID, itemName)
	if name == "Nom en chargement..." then
		PrintMessage("Le nom de l'objet est encore en chargement. Réessayez dans un instant.")
		return
	end

	local searchTerms = { name }
	local includedItemIDs = { [itemID] = true }
	local recipe = database and database.recipes and database.recipes[itemID]
	local missingComponents = false
	if recipe and type(recipe.reagents) == "table" then
		for _, reagent in ipairs(recipe.reagents) do
			local reagentID = tonumber(reagent.itemID)
			if reagentID and not includedItemIDs[reagentID] then
				local linkedName = type(reagent.itemLink) == "string"
					and reagent.itemLink:match("|h%[(.-)%]|h")
				local reagentName = GetItemName(reagentID, linkedName)
				if reagentName ~= "Nom en chargement..." then
					searchTerms[#searchTerms + 1] = reagentName
					includedItemIDs[reagentID] = true
				else
					missingComponents = true
				end
			end
		end
	end

	search("ConsumesList", searchTerms)
	if missingComponents then
		PrintMessage("Un ou plusieurs composants sont encore en chargement et n'ont pas été ajoutés. Réessayez dans un instant.")
	end
end

local function CommitEditedItemNames()
	if not database then
		return 0
	end

	local invalidCount = 0
	local unresolvedCount = 0
	for index = #database.items, 1, -1 do
		local entry = database.items[index]
		local row
		for _, candidate in ipairs(rowPool) do
			if candidate.index == index and candidate.nameInput and candidate.nameInput:IsShown() then
				row = candidate
				break
			end
		end

		if row then
			local text = (row.nameInput:GetText() or ""):match("^%s*(.-)%s*$")
			if text ~= row.nameInput.originalText then
				local itemID = GetItemID(text)
				if not itemID then
					local matchedName = LookupItemInfoByName(text)
					if not matchedName then
						unresolvedCount = unresolvedCount + 1
					elseif matchedName:lower() ~= text:lower() then
						table.remove(database.items, index)
						invalidCount = invalidCount + 1
					else
						unresolvedCount = unresolvedCount + 1
					end
				elseif not IsValidItemID(itemID) then
					table.remove(database.items, index)
					invalidCount = invalidCount + 1
				else
					local itemName = text:match("|h%[(.-)%]|h")
					local resolvedName, resolvedLink = LookupItemInfo(itemID)
					entry.itemID = itemID
					entry.name = resolvedName or itemName or text
					entry.itemLink = text:find("|Hitem:") and text or resolvedLink
					RequestItemInfo(itemID)
				end
			end
		end
	end

	if invalidCount > 0 then
		PrintMessage(invalidCount .. " objet(s) avec un nom invalide ont été retirés de la liste.")
	end
	if unresolvedCount > 0 then
		PrintMessage("Un ou plusieurs noms ne sont pas encore résolus. Vérifiez le nom ou réessayez après le chargement des données de l'objet.")
	end
	return unresolvedCount
end

local function ToggleRowComponents(row)
	if not row.componentToggle.hasComponents then
		return
	end

	local entry = database.items[row.index]
	if entry then
		entry.componentsExpanded = entry.componentsExpanded == false
		mainFrame:Render()
	end
end

local function SaveRowQuantity(row)
	local entry = database.items[row.index]
	if not entry then
		return
	end

	local value = tonumber(row.quantity:GetText())
	if value and value >= 1 then
		entry.quantity = math.floor(value)
		row.quantity:SetText(tostring(entry.quantity))
	else
		row.quantity:SetText(tostring(entry.quantity))
		PrintMessage("La quantité doit être un nombre supérieur à zéro.")
	end
end

local function CreateRow(index)
	local row = CreateFrame("Frame", nil, contentFrame)
	row.clickButton = CreateFrame("Button", nil, row)
	row.clickButton:SetPoint("TOPLEFT", row, "TOPLEFT", 23, 0)
	row.clickButton:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
	row.clickButton:SetHeight(34)
	row.clickButton:RegisterForClicks("LeftButtonUp")
	row.clickButton:SetScript("OnClick", function()
		ToggleRowComponents(row)
	end)

	row.iconButton = CreateFrame("Button", nil, row)
	row.iconButton:SetSize(25.3, 25.3)
	row.iconButton:SetPoint("TOPLEFT", row, "TOPLEFT", -2.65, -2.65)
	row.iconButton:SetFrameLevel(row.clickButton:GetFrameLevel() + 1)
	row.iconButton:SetScript("OnClick", function()
		local entry = database.items[row.index]
		if entry then
			SearchItemAtAuctionHouse(tonumber(entry.itemID), entry.name)
		end
	end)
	row.iconButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Rechercher l'objet et ses composants")
		GameTooltip:AddLine("Les composants connus sont ajoutés à la recherche Auctionator.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	row.iconButton:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	row.icon = row.iconButton:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(23.8, 23.8)
	row.icon:SetPoint("CENTER", row.iconButton, "CENTER")

	row.title = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 24, -2)
	row.title:SetJustifyH("LEFT")
	row.title:SetWordWrap(false)

	row.nameInput = CreateEditBox(row)
	row.nameInput:SetAutoFocus(false)
	row.nameInput:SetMaxLetters(120)
	row.nameInput:SetTextInsets(5, 5, 0, 0)
	row.nameInput:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		CommitEditedItemNames()
		mainFrame:Render()
	end)

	row.ownedCount = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.ownedCount:SetJustifyH("LEFT")

	row.price = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.price:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -17)
	row.price:SetJustifyH("RIGHT")
	row.price:SetWordWrap(false)

	row.totalPrice = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.totalPrice:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -17)
	row.totalPrice:SetWidth(1)
	row.totalPrice:SetJustifyH("RIGHT")
	row.totalPrice:SetWordWrap(false)

	row.quantity = CreateEditBox(row)
	row.quantity:SetSize(30, 22)
	row.quantity:SetPoint("TOPRIGHT", row, "TOPRIGHT", -55, -1)
	row.quantity:SetFrameLevel(row.clickButton:GetFrameLevel() + 1)
	row.quantity:SetAutoFocus(false)
	row.quantity:SetNumeric(true)
	row.quantity:SetMaxLetters(7)
	row.quantity:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	row.quantity:SetScript("OnEditFocusLost", function()
		SaveRowQuantity(row)
	end)

	row.remove = CreateButton(row, "-", 24)
	row.remove:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, 0)
	row.remove:SetScript("OnClick", function()
		table.remove(database.items, row.index)
		mainFrame:Render()
	end)

	row.moveUp = CreateFrame("Button", nil, row)
	row.moveUp:SetSize(29, 29)
	row.moveUp:SetPoint("TOPRIGHT", row, "TOPRIGHT", -26, -1)
	row.moveUp:SetFrameLevel(row.clickButton:GetFrameLevel() + 1)
	row.moveUp:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
	row.moveUp:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Down")
	row.moveUp:SetDisabledTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Disabled")
	row.moveUp:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Highlight", "ADD")
	row.moveUp:SetScript("OnClick", function()
		if row.quantity:HasFocus() then
			SaveRowQuantity(row)
			row.quantity:ClearFocus()
		end

		local entry = database.items[row.index]
		if not entry or row.index <= 1 or CommitEditedItemNames() > 0 then
			mainFrame:Render()
			return
		end

		local currentIndex
		for index, candidate in ipairs(database.items) do
			if candidate == entry then
				currentIndex = index
				break
			end
		end
		if currentIndex and currentIndex > 1 then
			database.items[currentIndex], database.items[currentIndex - 1] =
				database.items[currentIndex - 1], database.items[currentIndex]
		end
		mainFrame:Render()
	end)

	row.componentToggle = CreateFrame("Button", nil, row)
	row.componentToggle:SetSize(18, 18)
	row.componentToggle:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -8)
	row.componentToggle:SetFrameLevel(row.clickButton:GetFrameLevel() + 1)
	row.componentToggle.icon = row.componentToggle:CreateTexture(nil, "ARTWORK")
	row.componentToggle.icon:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
	row.componentToggle.icon:SetSize(15, 15)
	row.componentToggle.icon:SetPoint("CENTER", row.componentToggle, "CENTER", 0, 0)
	row.componentToggle.icon:SetVertexColor(0.90, 0.78, 0.48, 1)
	row.componentToggle:SetScript("OnClick", function()
		ToggleRowComponents(row)
	end)
	row.componentToggle:SetScript("OnEnter", function(self)
		if not self.hasComponents then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText("Recette inconnu")
			GameTooltip:Show()
		end
	end)
	row.componentToggle:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	row.components = {}
	row.componentIcons = {}
	row.componentCounts = {}
	row.componentPrices = {}
	return row
end

local function GetOrCreateComponentIcon(row, index)
	local componentIcon = row.componentIcons[index]
	if componentIcon then
		return componentIcon
	end

	componentIcon = row:CreateTexture(nil, "ARTWORK")
	componentIcon:SetSize(24.05, 24.05)
	row.componentIcons[index] = componentIcon
	return componentIcon
end

local function GetOrCreateComponent(row, index)
	local component = row.components[index]
	if component then
		return component
	end

	component = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	component:SetJustifyH("LEFT")
	row.components[index] = component
	return component
end

local function GetOrCreateComponentCount(row, index)
	local componentCount = row.componentCounts[index]
	if componentCount then
		return componentCount
	end

	componentCount = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	componentCount:SetJustifyH("LEFT")
	row.componentCounts[index] = componentCount
	return componentCount
end

local function GetOrCreateComponentPrice(row, index)
	local componentPrice = row.componentPrices[index]
	if componentPrice then
		return componentPrice
	end

	componentPrice = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	componentPrice:SetJustifyH("RIGHT")
	componentPrice:SetWidth(130)
	row.componentPrices[index] = componentPrice
	return componentPrice
end

local function RenderMainFrame()
	if not database or not contentFrame then
		return
	end

	editControls:Show()
	if editing then
		UpdateAddRowIcon()
	end
	if scrollFrame then
		scrollFrame:ClearAllPoints()
		scrollFrame:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 12, -24)
		scrollFrame:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -30, 25)
	end
	modeButton:SetText(editing and "Afficher" or "Modifier")
	messageText:Hide()

	local rowWidth = mainFrame:GetWidth() - 42
	local columnGap = 8
	local columnsWidth = math.max(0, rowWidth - 24 - 22 - (columnGap * 2))
	local quantityColumnWidth = math.floor(columnsWidth * 0.30)
	local unitPriceColumnWidth = math.floor((columnsWidth - quantityColumnWidth) / 2)
	local totalPriceColumnWidth = columnsWidth - quantityColumnWidth - unitPriceColumnWidth
	local unitPriceColumnLeft = 24 + quantityColumnWidth + columnGap
	local totalPriceColumnLeft = unitPriceColumnLeft + unitPriceColumnWidth + columnGap
	contentFrame:SetWidth(rowWidth)
	local offset = 0
	local shown = 0
	for index, entry in ipairs(database.items) do
		local itemID = tonumber(entry.itemID)
		local wanted = tonumber(entry.quantity) or 1
		if itemID and itemID > 0 and wanted > 0 then
			local owned = GetOwnedCount(itemID)
			if editing or owned < wanted then
				shown = shown + 1
				local row = rowPool[shown]
				if not row then
					row = CreateRow(shown)
					rowPool[shown] = row
				end

				row.index = index
				row.priceRequest = (row.priceRequest or 0) + 1
				local priceRequest = row.priceRequest
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 0, -offset)
				row:SetWidth(rowWidth)

				local itemName, itemLink = LookupItemInfo(itemID)
				entry.name = itemName or entry.name
				entry.itemLink = entry.itemLink or itemLink
				itemName = itemName or GetItemName(itemID, entry.name)
				row.icon:SetTexture(GetItemIconTexture(itemID))
				if editing then
					row.title:Hide()
					row.nameInput:ClearAllPoints()
					row.nameInput:SetPoint("TOPLEFT", row, "TOPLEFT", 30, -1)
					row.nameInput:SetSize(math.max(64, rowWidth - 129), 22)
					if not row.nameInput:IsShown() or row.nameInput.itemID ~= itemID
						or row.nameInput.entryIndex ~= index then
						row.nameInput:SetText(itemName)
						row.nameInput.originalText = itemName
						row.nameInput.itemID = itemID
						row.nameInput.entryIndex = index
					end
					row.nameInput:Show()
					row.ownedCount:Hide()
					row.price:SetText("")
					row.totalPrice:SetText("")
					row.quantity:ClearAllPoints()
					row.quantity:SetPoint("TOPRIGHT", row, "TOPRIGHT", -55, -1)
					if not row.quantity:HasFocus() then
						row.quantity:SetText(tostring(wanted))
					end
					row.quantity:Show()
					row.remove:Show()
					if index > 1 then
						row.moveUp:Show()
					else
						row.moveUp:Hide()
					end
					row.componentToggle:Hide()
					row.clickButton:Hide()
					for _, component in ipairs(row.components) do
						component:Hide()
					end
					for _, componentIcon in ipairs(row.componentIcons) do
						componentIcon:Hide()
					end
					for _, componentCount in ipairs(row.componentCounts) do
						componentCount:Hide()
					end
					for _, componentPrice in ipairs(row.componentPrices) do
						componentPrice:Hide()
					end
					row:SetHeight(30)
					offset = offset + 32
				else
					row.nameInput:Hide()
					row.title:Show()
					row.title:SetText(itemName)
					row.ownedCount:ClearAllPoints()
					row.ownedCount:SetPoint("TOPLEFT", row, "TOPLEFT", 24, -17)
					row.ownedCount:SetWidth(quantityColumnWidth)
					row.ownedCount:SetText(owned .. "/" .. wanted)
					local missingRatio = math.max(0, math.min(1, (wanted - owned) / wanted))
					row.ownedCount:SetTextColor(1, 1 - missingRatio, 1 - missingRatio)
					row.ownedCount:Show()
					local recipe = database.recipes[itemID]
					local hasComponents = recipe and type(recipe.reagents) == "table"
						and #recipe.reagents > 0
					row.componentToggle.hasComponents = hasComponents and true or false
					row.componentToggle:SetEnabled(true)
					row.componentToggle.icon:SetVertexColor(
						row.componentToggle.hasComponents and 0.90 or 0.45,
						row.componentToggle.hasComponents and 0.78 or 0.45,
						row.componentToggle.hasComponents and 0.48 or 0.45,
						row.componentToggle.hasComponents and 1 or 0.65
					)
					row.componentToggle:Show()
					if hasComponents then
						row.componentToggle.icon:SetRotation(entry.componentsExpanded == false and 0 or -1.5708)
					else
						row.componentToggle.icon:SetRotation(0)
					end
					row.title:SetWidth(rowWidth - 48)
					row.price:ClearAllPoints()
					row.totalPrice:ClearAllPoints()
					row.price:SetPoint("TOPLEFT", row, "TOPLEFT", unitPriceColumnLeft, -17)
					row.price:SetWidth(unitPriceColumnWidth)
					row.totalPrice:SetPoint("TOPLEFT", row, "TOPLEFT", totalPriceColumnLeft, -17)
					row.totalPrice:SetText("")
					row.totalPrice:SetWidth(totalPriceColumnWidth)
					row.price:SetText("Recherche...")
					local missingCount = wanted - owned
					GetAuctionPrice(itemID, entry.itemLink or (recipe and recipe.itemLink), function(price, priceKind)
						if row.priceRequest == priceRequest then
							local totalPrice = type(price) == "number" and price > 0
								and price * missingCount or nil
							row.price:SetText(FormatPrice(price, priceKind))
							row.totalPrice:SetText(FormatPrice(totalPrice, priceKind))
						end
					end)
					row.quantity:Hide()
					row.remove:Hide()
					row.moveUp:Hide()
					row.clickButton:Show()

					local componentsShown = 0
					if entry.componentsExpanded ~= false and recipe and type(recipe.reagents) == "table" then
						local outputCount = tonumber(recipe.outputCount) or 1
						local craftsNeeded = math.ceil((wanted - owned) / math.max(outputCount, 1))
						for _, reagent in ipairs(recipe.reagents) do
							local reagentID = tonumber(reagent.itemID)
							local reagentCount = tonumber(reagent.count)
							if reagentID and reagentCount and reagentCount > 0 then
								componentsShown = componentsShown + 1
								local required = reagentCount * craftsNeeded
								local component = GetOrCreateComponent(row, componentsShown)
								component:ClearAllPoints()
								component:SetPoint("TOPLEFT", row, "TOPLEFT", 48, -36 - ((componentsShown - 1) * 32))
								component:SetWidth(rowWidth - 52)
								component:SetText(GetItemName(reagentID))
								component:Show()

								local componentIcon = GetOrCreateComponentIcon(row, componentsShown)
								componentIcon:ClearAllPoints()
								componentIcon:SetPoint("TOPLEFT", row, "TOPLEFT", 20,
									-35 - ((componentsShown - 1) * 32))
								componentIcon:SetTexture(GetItemIconTexture(reagentID))
								componentIcon:Show()

								local componentCount = GetOrCreateComponentCount(row, componentsShown)
								componentCount:ClearAllPoints()
								componentCount:SetPoint("TOPLEFT", row, "TOPLEFT", 48,
									-50 - ((componentsShown - 1) * 32))
								componentCount:SetWidth(80)
								local componentOwned = GetOwnedCount(reagentID)
								componentCount:SetText(componentOwned .. "/" .. required)
								local componentMissingRatio = math.max(0,
									math.min(1, (required - componentOwned) / required))
								componentCount:SetTextColor(1,
									1 - componentMissingRatio, 1 - componentMissingRatio)
								componentCount:Show()

								local componentPrice = GetOrCreateComponentPrice(row, componentsShown)
								componentPrice:ClearAllPoints()
								componentPrice:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2,
									-50 - ((componentsShown - 1) * 32))
								componentPrice:SetText("Recherche du prix...")
								GetAuctionPrice(reagentID, reagent.itemLink, function(price, priceKind)
									if row.priceRequest == priceRequest then
										componentPrice:SetText(FormatPrice(price, priceKind))
									end
								end)
								componentPrice:Show()
							end
						end
					end
					for componentIndex = componentsShown + 1, #row.components do
						row.components[componentIndex]:Hide()
						if row.componentIcons[componentIndex] then
							row.componentIcons[componentIndex]:Hide()
						end
						if row.componentCounts[componentIndex] then
							row.componentCounts[componentIndex]:Hide()
						end
						row.componentPrices[componentIndex]:Hide()
					end

					local rowHeight = 34 + (componentsShown * 32)
					row:SetHeight(rowHeight)
					offset = offset + rowHeight + 4
				end
				row:Show()
			end
		end
	end

	for index = shown + 1, #rowPool do
		rowPool[index]:Hide()
	end

	if editing and addRowFrame then
		addRowFrame:ClearAllPoints()
		addRowFrame:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 0, -offset)
		addRowFrame:SetSize(rowWidth, 26)
		addRowInput:SetWidth(math.max(64, rowWidth - 129))
		addRowFrame:Show()
		offset = offset + 30
	else
		if addRowFrame then
			addRowFrame:Hide()
		end
	end

	if shown == 0 then
		if editing then
			messageText:Hide()
		else
			messageText:SetText("Aucun objet manquant dans votre inventaire.")
			messageText:Show()
		end
	end

	contentFrame:SetHeight(math.max(offset, 1))
	UpdateMinimapIcon()
end

local function AddCurrentItem(targetItemInput, targetQuantityInput)
	local itemText = targetItemInput:GetText() or ""
	local itemID = GetItemID(itemText)
	local quantity = tonumber(targetQuantityInput:GetText())
	if not itemID or not IsValidItemID(itemID) then
		PrintMessage("Objet introuvable ou nom invalide. Saisissez un nom valide, un lien ou un ID existant.")
		return
	end
	if not quantity or quantity < 1 then
		PrintMessage("La quantité doit être un nombre supérieur à zéro.")
		return
	end
	quantity = math.floor(quantity)
	local itemName = itemText:match("|h%[(.-)%]|h")
	local itemLink = itemText:find("|Hitem:") and itemText or nil
	if not itemName then
		local resolvedName, resolvedLink = LookupItemInfo(itemID)
		itemName = resolvedName
		itemLink = itemLink or resolvedLink
	else
		local _, resolvedLink = LookupItemInfo(itemID)
		itemLink = itemLink or resolvedLink
	end

	for _, entry in ipairs(database.items) do
		if tonumber(entry.itemID) == itemID then
			entry.quantity = quantity
			entry.name = itemName or entry.name
			entry.itemLink = itemLink or entry.itemLink
			targetItemInput:SetText("")
			targetQuantityInput:SetText("1")
			mainFrame:Render()
			return
		end
	end

	database.items[#database.items + 1] = {
		itemID = itemID,
		quantity = quantity,
		name = itemName,
		itemLink = itemLink,
	}
	RequestItemInfo(itemID)
	targetItemInput:SetText("")
	targetQuantityInput:SetText("1")
	mainFrame:Render()
end

local function ScanModernRecipeList()
	local tradeSkillAPI = _G.C_TradeSkillUI
	if type(tradeSkillAPI) ~= "table"
		or type(tradeSkillAPI.GetAllRecipeIDs) ~= "function"
		or type(tradeSkillAPI.GetRecipeInfo) ~= "function"
		or type(tradeSkillAPI.GetRecipeSchematic) ~= "function" then
		return false
	end

	for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
		local check = tradeSkillAPI[name] or _G[name]
		if type(check) == "function" and check() then
			return true
		end
	end

	local recipeIDs = tradeSkillAPI.GetAllRecipeIDs()
	if type(recipeIDs) ~= "table" or #recipeIDs == 0 then
		return false
	end

	local basicReagentType = _G.Enum and _G.Enum.CraftingReagentType
		and _G.Enum.CraftingReagentType.Basic
	local scannedRecipe = false
	for _, recipeID in ipairs(recipeIDs) do
		local info = tradeSkillAPI.GetRecipeInfo(recipeID)
		if type(info) == "table" and not info.isRecraft and not info.isSalvageRecipe then
			local schematic = tradeSkillAPI.GetRecipeSchematic(recipeID, false)
			if type(schematic) == "table" then
				local outputLink = tradeSkillAPI.GetRecipeItemLink
					and tradeSkillAPI.GetRecipeItemLink(recipeID)
				local outputID = tonumber(schematic.outputItemID)
					or (outputLink and tonumber(outputLink:match("item:(%d+)")))
				if outputID then
					local reagents = {}
					for reagentIndex, slot in ipairs(schematic.reagentSlotSchematics or {}) do
						local reagent = slot.reagents and slot.reagents[1]
						local isBasic = not basicReagentType or not slot.reagentType
							or slot.reagentType == basicReagentType
						if slot.required ~= false and isBasic and reagent and reagent.itemID then
							local reagentLink = tradeSkillAPI.GetRecipeReagentItemLink
								and tradeSkillAPI.GetRecipeReagentItemLink(recipeID, reagentIndex)
							reagents[#reagents + 1] = {
								itemID = reagent.itemID,
								count = tonumber(slot.quantityRequired) or 1,
								itemLink = reagentLink,
							}
						end
					end

					if #reagents > 0 then
						local outputCount
						if type(tradeSkillAPI.GetRecipeNumItemsProduced) == "function" then
							outputCount = tonumber((tradeSkillAPI.GetRecipeNumItemsProduced(recipeID)))
						end
						outputCount = outputCount or tonumber(schematic.quantityMin) or 1
						database.recipes[outputID] = {
							outputCount = math.max(1, outputCount),
							itemLink = outputLink,
							reagents = reagents,
						}
						scannedRecipe = true
					end
				end
			end
		end
	end
	return scannedRecipe
end

local function ScanRecipeList(kind)
	local countFunction, infoFunction, itemLinkFunction
	local numReagentsFunction, reagentInfoFunction, reagentLinkFunction, numMadeFunction
	if kind == "craft" then
		countFunction = GetNumCrafts
		infoFunction = GetCraftInfo
		itemLinkFunction = GetCraftItemLink
		numReagentsFunction = GetCraftNumReagents
		reagentInfoFunction = GetCraftReagentInfo
		reagentLinkFunction = GetCraftReagentItemLink
		numMadeFunction = GetCraftNumMade
		if type(IsCraftTradeSkillLinked) == "function" and IsCraftTradeSkillLinked() then
			return
		end
	else
		countFunction = GetNumTradeSkills
		infoFunction = GetTradeSkillInfo
		itemLinkFunction = GetTradeSkillItemLink
		numReagentsFunction = GetTradeSkillNumReagents
		reagentInfoFunction = GetTradeSkillReagentInfo
		reagentLinkFunction = GetTradeSkillReagentItemLink
		numMadeFunction = GetTradeSkillNumMade
		if type(IsTradeSkillLinked) == "function" and IsTradeSkillLinked() then
			return
		end
	end

	if type(countFunction) ~= "function" or type(infoFunction) ~= "function"
		or type(itemLinkFunction) ~= "function" or type(numReagentsFunction) ~= "function"
		or type(reagentInfoFunction) ~= "function" or type(reagentLinkFunction) ~= "function" then
		return
	end

	for index = 1, countFunction() do
		local name, skillType
		if kind == "craft" then
			local rank
			name, rank, skillType = infoFunction(index)
		else
			name, skillType = infoFunction(index)
		end
		if name and skillType ~= "header" and skillType ~= "subheader" then
			local outputLink = itemLinkFunction(index)
			local outputID = outputLink and tonumber(outputLink:match("item:(%d+)")) or GetItemID(name)
			if outputID then
				local minimumMade = 1
				if type(numMadeFunction) == "function" then
					minimumMade = tonumber((numMadeFunction(index))) or 1
				end

				local reagents = {}
				for reagentIndex = 1, numReagentsFunction(index) do
					local reagentName, _, reagentCount = reagentInfoFunction(index, reagentIndex)
					local reagentLink = reagentLinkFunction(index, reagentIndex)
					local reagentID = reagentLink and tonumber(reagentLink:match("item:(%d+)"))
					reagentID = reagentID or GetItemID(reagentName)
					reagentCount = tonumber(reagentCount)
					if reagentID and reagentCount and reagentCount > 0 then
						reagents[#reagents + 1] = {
							itemID = reagentID,
							count = reagentCount,
							itemLink = reagentLink,
						}
					end
				end

				if #reagents > 0 then
					database.recipes[outputID] = {
						outputCount = math.max(1, minimumMade),
						itemLink = outputLink,
						reagents = reagents,
					}
				end
			end
		end
	end
end

local function ScanRecipes(kind)
	local scannedModern = kind ~= "craft" and ScanModernRecipeList()
	if not scannedModern then
		if kind then
			ScanRecipeList(kind)
		else
			ScanRecipeList("trade")
			ScanRecipeList("craft")
		end
	end

	if mainFrame and mainFrame:IsShown() then
		mainFrame:Render()
	end
end

local function ScheduleRecipeScan(kind)
	if C_Timer and type(C_Timer.After) == "function" then
		C_Timer.After(0.5, function()
			ScanRecipes(kind)
		end)
	else
		ScanRecipes(kind)
	end
end

local function CreateMainFrame()
	mainFrame = CreateFrame("Frame", "ConsumesListMainFrame", UIParent, "PortraitFrameTemplate")
	mainFrame.Render = RenderMainFrame
	if ButtonFrameTemplate_HidePortrait then
		ButtonFrameTemplate_HidePortrait(mainFrame)
	end
	mainFrame:SetResizable(true)
	if mainFrame.SetResizeBounds then
		mainFrame:SetResizeBounds(260, 240, 900, 900)
	else
		mainFrame:SetMinResize(260, 240)
		mainFrame:SetMaxResize(900, 900)
	end
	local frameWidth = math.max(260, math.min(900, tonumber(database.frameWidth) or 308))
	local frameHeight = math.max(240, math.min(900, tonumber(database.frameHeight) or 340))
	mainFrame:SetSize(frameWidth, frameHeight)
	mainFrame:SetPoint("CENTER")
	mainFrame:SetMovable(true)
	mainFrame:EnableMouse(true)
	mainFrame:SetClampedToScreen(true)
	mainFrame:RegisterForDrag("LeftButton")
	mainFrame:SetScript("OnDragStart", function(self)
		if not self.isResizing then
			self:StartMoving()
		end
	end)
	mainFrame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		database.frameWidth = math.floor(self:GetWidth() + 0.5)
		database.frameHeight = math.floor(self:GetHeight() + 0.5)
	end)
	mainFrame:SetScript("OnShow", function()
		mainFrame:Render()
	end)

	if mainFrame.SetTitle then
		mainFrame:SetTitle("Consumes List")
	elseif mainFrame.TitleContainer and mainFrame.TitleContainer.TitleText then
		mainFrame.TitleContainer.TitleText:SetText("Consumes List")
	elseif mainFrame.TitleText then
		mainFrame.TitleText:SetText("Consumes List")
	else
		local title = mainFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		title:SetPoint("TOP", mainFrame, "TOP", 0, -8)
		title:SetText("Consumes List")
	end
	if mainFrame.CloseButton then
		mainFrame.CloseButton:SetScript("OnClick", function()
			mainFrame:Hide()
		end)
	end

	local resizeHandle = CreateFrame("Button", nil, mainFrame)
	resizeHandle:SetSize(16, 16)
	resizeHandle:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -6, 6)
	resizeHandle:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	resizeHandle:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	resizeHandle:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	resizeHandle:SetScript("OnMouseDown", function(self, button)
		if button == "LeftButton" then
			local frame = self:GetParent()
			frame.isResizing = true
			frame:StartSizing("BOTTOMRIGHT")
		end
	end)
	resizeHandle:SetScript("OnMouseUp", function(self)
		local frame = self:GetParent()
		frame:StopMovingOrSizing()
		frame.isResizing = false
		database.frameWidth = math.floor(frame:GetWidth() + 0.5)
		database.frameHeight = math.floor(frame:GetHeight() + 0.5)
		frame:Render()
	end)

	modeButton = CreateButton(mainFrame, "Modifier", 72)
	modeButton:SetScript("OnClick", function()
		if editing and CommitEditedItemNames() > 0 then
			return
		end
		editing = not editing
		mainFrame:Render()
	end)

	editControls = CreateFrame("Frame", nil, mainFrame)
	editControls:SetPoint("BOTTOMLEFT", mainFrame, "BOTTOMLEFT", 12, 1)
	editControls:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -12, 1)
	editControls:SetHeight(24)

	modeButton:ClearAllPoints()
	modeButton:SetPoint("TOPLEFT", editControls, "TOPLEFT", -7, 0)
	local function PasteItemLink(link)
		if not editing or type(link) ~= "string" or not IsShiftKeyDown() or not GetItemID(link) then
			return
		end

		if addRowInput and addRowInput:IsVisible() and addRowInput:HasFocus() then
			addRowInput:SetText(link)
			addRowInput:SetCursorPosition(string.len(link))
			addRowInput:SetFocus()
		end
	end
	if type(hooksecurefunc) == "function" then
		if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
			hooksecurefunc(ChatFrameUtil, "InsertLink", PasteItemLink)
		end
		if type(HandleModifiedItemClick) == "function" then
			hooksecurefunc("HandleModifiedItemClick", PasteItemLink)
		end
		if type(ChatEdit_InsertLink) == "function" then
			hooksecurefunc("ChatEdit_InsertLink", PasteItemLink)
		end
	end

	scrollFrame = CreateFrame("ScrollFrame", nil, mainFrame, "UIPanelScrollFrameTemplate")
	scrollFrame:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 12, -24)
	scrollFrame:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -30, 25)

	contentFrame = CreateFrame("Frame", nil, scrollFrame)
	contentFrame:SetSize(mainFrame:GetWidth() - 42, 1)
	scrollFrame:SetScrollChild(contentFrame)
	addRowFrame = CreateFrame("Frame", nil, contentFrame)
	addRowIcon = addRowFrame:CreateTexture(nil, "ARTWORK")
	addRowIcon:SetSize(23.8, 23.8)
	addRowIcon:SetPoint("TOPLEFT", addRowFrame, "TOPLEFT", 0, -1)
	addRowIcon:SetTexture(134400)

	addRowInput = CreateEditBox(addRowFrame)
	addRowInput:SetPoint("TOPLEFT", addRowFrame, "TOPLEFT", 30, -1)
	addRowInput:SetHeight(22)
	addRowInput:SetAutoFocus(false)
	addRowInput:SetMaxLetters(120)
	addRowInput:SetTextInsets(5, 5, 0, 0)
	addRowInput:SetScript("OnTextChanged", UpdateAddRowIcon)
	addRowInput:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		AddCurrentItem(addRowInput, addRowQuantityInput)
	end)

	addRowQuantityInput = CreateEditBox(addRowFrame)
	addRowQuantityInput:SetSize(30, 22)
	addRowQuantityInput:SetPoint("RIGHT", addRowFrame, "RIGHT", -55, 0)
	addRowQuantityInput:SetAutoFocus(false)
	addRowQuantityInput:SetNumeric(true)
	addRowQuantityInput:SetMaxLetters(7)
	addRowQuantityInput:SetText("1")
	addRowQuantityInput:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		AddCurrentItem(addRowInput, addRowQuantityInput)
	end)

	local addRowButton = CreateButton(addRowFrame, "+", 24)
	addRowButton:SetPoint("RIGHT", addRowFrame, "RIGHT", -2, 0)
	addRowButton:SetScript("OnClick", function()
		AddCurrentItem(addRowInput, addRowQuantityInput)
	end)
	messageText = contentFrame:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	messageText:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 2, -4)
	messageText:SetJustifyH("LEFT")

	mainFrame:Hide()
	return mainFrame
end

local function ToggleWindow()
	if not mainFrame then
		return
	end
	if mainFrame:IsShown() then
		mainFrame:Hide()
	else
		mainFrame:Show()
		mainFrame:Render()
	end
end

local function PlaceMinimapButton(button, angle)
	if not Minimap then
		return
	end
	local radius = (Minimap:GetWidth() or 140) / 2 + 5
	local radians = math.rad(angle)
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(radians) * radius, math.sin(radians) * radius)
end

local function GetMinimapCursorAngle()
	local centerX, centerY = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	local cursorX, cursorY = GetCursorPosition()
	return math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
end

local function CreateMinimapButton()
	if not Minimap then
		return
	end

	local button = CreateFrame("Button", "ConsumesListMinimapButton", Minimap)
	button:SetSize(32, 32)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	background:SetSize(24, 24)
	background:SetPoint("CENTER")

	minimapIcon = button:CreateTexture(nil, "ARTWORK")
	minimapIcon:SetTexture("Interface\\AddOns\\ConsumesList\\ConsumesListIcon.tga")
	minimapIcon:SetSize(20, 20)
	minimapIcon:SetPoint("CENTER")

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(54, 54)
	border:SetPoint("TOPLEFT")

	button:SetScript("OnClick", ToggleWindow)
	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function(draggedButton)
			local angle = GetMinimapCursorAngle()
			database.minimapAngle = angle
			PlaceMinimapButton(draggedButton, angle)
		end)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("Consumes List")
		GameTooltip:AddLine("Cliquer pour ouvrir la liste.", 1, 1, 1)
		GameTooltip:AddLine("Glisser pour déplacer le bouton.", 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	PlaceMinimapButton(button, tonumber(database.minimapAngle) or 225)
	UpdateMinimapIcon()
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
local function RegisterOptionalEvent(eventName)
	pcall(eventFrame.RegisterEvent, eventFrame, eventName)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local loadedAddon = ...
		if loadedAddon ~= addonName then
			return
		end

		ShoppingListDB = type(ShoppingListDB) == "table" and ShoppingListDB or {}
		ShoppingListDB.items = type(ShoppingListDB.items) == "table" and ShoppingListDB.items or {}
		ShoppingListDB.recipes = type(ShoppingListDB.recipes) == "table" and ShoppingListDB.recipes or {}
		database = ShoppingListDB
		CreateMainFrame()
		CreateMinimapButton()

		SLASH_CONSUMESLIST1 = "/consumeslist"
		SlashCmdList.CONSUMESLIST = ToggleWindow
		SLASH_SHOPPINGLIST1 = "/shoppinglist"
		SLASH_SHOPPINGLIST2 = "/sl"
		SlashCmdList.SHOPPINGLIST = ToggleWindow

		for _, name in ipairs({
			"BAG_UPDATE",
			"BAG_UPDATE_DELAYED",
			"PLAYERBANKSLOTS_CHANGED",
			"BANKFRAME_OPENED",
			"BANKFRAME_CLOSED",
			"GET_ITEM_INFO_RECEIVED",
			"PLAYER_ENTERING_WORLD",
		}) do
			RegisterOptionalEvent(name)
		end
		for _, name in ipairs({
			"TRADE_SKILL_SHOW",
			"TRADE_SKILL_LIST_UPDATE",
			"TRADE_SKILL_UPDATE",
			"TRADE_SKILL_DATA_SOURCE_CHANGED",
			"CRAFT_SHOW",
			"CRAFT_UPDATE",
		}) do
			RegisterOptionalEvent(name)
		end
		local auctionMaster = _G.AuctionMaster and _G.AuctionMaster.API
		if auctionMaster and type(auctionMaster.AddDataChangeListener) == "function" then
			auctionMaster.AddDataChangeListener(function()
				if mainFrame and mainFrame:IsShown() then
					mainFrame:Render()
				end
			end)
		end
		mainFrame:Render()
	elseif event == "GET_ITEM_INFO_RECEIVED" then
		local itemID = ...
		local name = itemID and LookupItemInfo(itemID)
		if name then
			for _, entry in ipairs(database.items) do
				if tonumber(entry.itemID) == itemID then
					entry.name = name
				end
			end
		end
		if mainFrame and mainFrame:IsShown() then
			mainFrame:Render()
		else
			UpdateMinimapIcon()
		end
	elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE"
		or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
		ScheduleRecipeScan("trade")
	elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
		ScheduleRecipeScan("craft")
	elseif mainFrame and mainFrame:IsShown() then
		mainFrame:Render()
	else
		UpdateMinimapIcon()
	end
end)
