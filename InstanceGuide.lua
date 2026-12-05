local _, atlas = ...

local guideAliases = {
    ["The Barrow Deeps (Blackmaw approach)"]="Barrow Deeps",
    ["The Barrow Deeps (Mount Hyjal)"]="Barrow Deeps",
}

local blackrockChoices = {
    {"Molten Core","Molten Core"}, {"Blackwing Lair","Blackwing Lair"},
    {"Blackrock Depths","Blackrock Depths"}, {"Lower Spire","Lower Blackrock Spire"},
    {"Upper Spire","Upper Blackrock Spire"},
}
local guideGroups = {
    ["Blackrock raids"]=blackrockChoices,
    ["Blackrock Mountain"]=blackrockChoices,
    ["Dire Maul"]={{"East","Dire Maul: East"},{"West","Dire Maul: West"},{"North","Dire Maul: North"}},
    ["Scarlet Monastery"]={
        {"Graveyard","Scarlet Monastery: Graveyard"},{"Library","Scarlet Monastery: Library"},
        {"Armory","Scarlet Monastery: Armory"},{"Cathedral","Scarlet Monastery: Cathedral"},
    },
    ["Ahn'Qiraj Gates"]={{"Ruins","Ruins of Ahn'Qiraj"},{"Temple","Temple of Ahn'Qiraj"}},
}
local blackrockApproaches = {
    ["Blackrock Depths"]="Inside Blackrock Mountain, descend the central chains and follow the lower quarry tunnels to the dungeon.",
    ["Lower Blackrock Spire"]="Inside Blackrock Mountain, use the upper ledge and enter the spire. The lower route begins past the entrance hall.",
    ["Upper Blackrock Spire"]="Enter Blackrock Spire from the upper ledge inside Blackrock Mountain. Take the upper wing from the entrance hall.",
    ["Molten Core"]="Inside Blackrock Mountain, use the Molten Core entrance via Blackrock Depths. Attuned players can check the shortcut at Lothos Riftwaker.",
    ["Blackwing Lair"]="Use the route through Upper Blackrock Spire or the attunement shortcut from Blackrock Mountain if available.",
}
local groupDefaults = {["Blackrock Mountain"]=3}

local frame
local bossColors = {
    {1,.70,.30}, {.46,.83,1}, {.70,.90,.48}, {.97,.63,.84},
    {.80,.67,1}, {1,.56,.47}, {.40,.90,.82}, {.94,.86,.54}, {.77,.81,.94},
}
local directions = {"north","northeast","east","southeast","south","southwest","west","northwest"}

local function safe(api,...)
    if type(api) ~= "function" then return end
    local ok,a,b = pcall(api,...)
    if ok then return a,b end
end

local function readXY(position)
    if not position then return end
    local x,y = position.x,position.y
    if type(x) ~= "number" or type(y) ~= "number" then
        x,y = safe(position.GetXY,position)
    end
    if issecretvalue and (issecretvalue(x) or issecretvalue(y)) then return end
    if type(x) == "number" and type(y) == "number" then return x,y end
end

function atlas.GetEntranceBearing(playerX,playerY,targetX,targetY,width,height)
    local east,north = (targetX-playerX)*(width or 1),(playerY-targetY)*(height or 1)
    if east == 0 and north == 0 then return end
    local angle = math.deg(math.atan2(east,north)) % 360
    return directions[math.floor((angle+22.5)/45)%8+1]
end

function atlas.GetPlayerMapPoint()
    local current = safe(C_Map.GetBestMapForUnit,"player")
    if not current then return end
    local x,y = readXY(safe(C_Map.GetPlayerMapPosition,current,"player"))
    if x then return {mapID=current,x=x,y=y} end
end

local function playerRoute(point, project)
    local player = atlas.GetPlayerMapPoint()
    if not player then return end

    -- Prefer the entrance's zone, then try common parent maps.
    local mapID = point.mapID
    for _=1,5 do
        if not mapID or mapID == 0 then break end
        local px,py = project(player,mapID)
        local tx,ty = project(point,mapID)
        if px and py and tx and ty then
            local width,height = safe(C_Map.GetMapWorldSize,mapID)
            if not (width and height and width > 0 and height > 0) then
                local layers = safe(C_Map.GetMapArtLayers,mapID)
                local layer = layers and layers[1]
                width,height = layer and layer.layerWidth or 1,layer and layer.layerHeight or 1
            end
            local rotation = math.atan2(-(tx-px)*width,(py-ty)*height)
            return player,atlas.GetEntranceBearing(px,py,tx,ty,width,height),rotation
        end
        local info = safe(C_Map.GetMapInfo,mapID)
        mapID = info and info.parentMapID
    end
    return player
end

local function distanceToEntrance(player,point)
    if not (player and CreateVector2D and C_Map.GetWorldPosFromMapPos) then return end
    local sourceMap,source = safe(C_Map.GetWorldPosFromMapPos,player.mapID,CreateVector2D(player.x,player.y))
    local targetMap,target = safe(C_Map.GetWorldPosFromMapPos,point.mapID,CreateVector2D(point.x,point.y))
    if not (sourceMap and sourceMap == targetMap and source and target) then return end
    local sx,sy = readXY(source)
    local tx,ty = readXY(target)
    if not (sx and tx) then return end
    return math.sqrt((tx-sx)^2+(ty-sy)^2)
end

local waypointHUD, navigation
local function updateNavigation()
    local target,project = navigation.point,navigation.project
    if C_Map.GetUserWaypoint then
        local waypoint = safe(C_Map.GetUserWaypoint)
        local x,y = readXY(waypoint and waypoint.position)
        if not (x and y and waypoint.uiMapID == target.mapID
            and math.abs(x-target.x)<.001 and math.abs(y-target.y)<.001) then
            navigation = nil
            waypointHUD:Hide()
            return
        end
    end
    local player,_,rotation = playerRoute(target,project)
    local distance = distanceToEntrance(player,target)
    if distance and distance <= 8 then
        navigation = nil
        waypointHUD:Hide()
        return
    end
    local facing = safe(GetPlayerFacing)
    local hasDirection = rotation ~= nil and facing ~= nil
    waypointHUD.arrow:SetShown(hasDirection)
    if hasDirection then
        -- The artwork points up at zero, and facing and texture angles both increase counterclockwise.
        waypointHUD.arrow:SetRotation(rotation-facing)
    end
    waypointHUD.caption:SetText(distance and ("%s  |  %d yd"):format(target.name,math.floor(distance+.5))
        or target.name .. "  |  Distance unavailable")
end

local function startNavigation(point,project)
    if not waypointHUD then
        waypointHUD = CreateFrame("Frame",nil,UIParent)
        waypointHUD:SetSize(250,61)
        waypointHUD:SetPoint("CENTER",UIParent,"CENTER",0,110)
        waypointHUD:SetFrameStrata("MEDIUM")
        local dismiss = CreateFrame("Button",nil,waypointHUD)
        dismiss:SetPoint("TOP")
        dismiss:SetSize(36,36)
        dismiss:RegisterForClicks("RightButtonUp")
        dismiss:SetScript("OnClick",function()
            navigation = nil
            waypointHUD:Hide()
        end)
        waypointHUD.arrow = dismiss:CreateTexture(nil,"ARTWORK")
        waypointHUD.arrow:SetTexture("Interface\\AddOns\\NexosAtlas\\Art\\WaypointArrow")
        waypointHUD.arrow:SetAllPoints(dismiss)
        waypointHUD.caption = waypointHUD:CreateFontString(nil,"OVERLAY","GameFontNormal")
        waypointHUD.caption:SetPoint("TOP",waypointHUD.arrow,"BOTTOM",0,-3)
        waypointHUD.caption:SetShadowOffset(1,-1)
        local time = 0
        waypointHUD:SetScript("OnUpdate",function(_,elapsed)
            time = time+elapsed
            if time < .15 then return end
            time = 0
            updateNavigation()
        end)
    end
    navigation = {point=point,project=project}
    waypointHUD:Show()
    updateNavigation()
end

local function clientBosses(point)
    local result = {}
    if type(EJ_GetInstanceByIndex) ~= "function"
        or type(EJ_GetEncounterInfoByIndex) ~= "function" then return result end
    local raid = point.instanceAtlas == "Raid"
    for index=1,100 do
        local id,name = safe(EJ_GetInstanceByIndex,index,raid)
        if not id then break end
        if name == point.name then
            for encounter=1,50 do
                local boss = safe(EJ_GetEncounterInfoByIndex,encounter,id)
                if not boss then break end
                result[#result+1] = {boss}
            end
            break
        end
    end
    return result
end

local function heading(parent,text,size)
    local label = parent:CreateFontString(nil,"OVERLAY",size or "GameFontNormal")
    label:SetText(text)
    label:SetJustifyH("LEFT")
    return label
end

local function button(parent,text,width,action)
    local item = CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    item:SetSize(width,24)
    item:SetText(text)
    item:SetScript("OnClick",action)
    return item
end

local lootIconSize, lootIconGap, lootIconsPerRow = 34, 8, 8
local requestedIcons = {}

local function itemLink(item)
    local _,link = safe(GetItemInfo,item[1])
    return link or (type(item[1]) == "number" and "item:"..item[1])
end

local function refreshLootIcon(control)
    local item = control.item
    local icon = C_Item and safe(C_Item.GetItemIconByID,item[1])
    if not icon and GetItemInfoInstant then
        local _,_,_,_,texture = GetItemInfoInstant(item[1])
        icon = texture
    end
    if icon == 134400 then icon = nil end
    if not icon and type(item[1]) == "number" and C_Item and not requestedIcons[item[1]] then
        requestedIcons[item[1]] = true
        safe(C_Item.RequestLoadItemDataByID,item[1])
    end
    control.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_Bag_10")
end

local function showLootTooltip(control)
    local item = control.item
    local link = itemLink(item)
    GameTooltip:SetOwner(control,"ANCHOR_RIGHT")
    if link then
        GameTooltip:SetHyperlink(link)
        GameTooltip:AddLine("Ctrl-click to preview appearance",.68,.78,.9)
    else
        GameTooltip:AddLine(item[2],1,.82,0,true)
        if item[3] then GameTooltip:AddLine(item[3],1,1,1,true) end
    end
    if item[4] then GameTooltip:AddLine(item[4],.68,.78,.9,true) end
    GameTooltip:Show()
end

local function makeLootIcon(row)
    local control = CreateFrame("Button",nil,row)
    control:SetSize(lootIconSize,lootIconSize)
    control.icon = control:CreateTexture(nil,"ARTWORK")
    control.icon:SetAllPoints()
    control:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    control:SetScript("OnEnter",showLootTooltip)
    control:SetScript("OnLeave",function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    control:SetScript("OnClick",function(self)
        if IsControlKeyDown() or (IsModifiedClick and IsModifiedClick("DRESSUP")) then
            local link = itemLink(self.item)
            if link then safe(DressUpItemLink or DressUpLink,link) end
        end
    end)
    return control
end

local function rows(entries)
    frame.scroll:SetVerticalScroll(0)
    local y = -4
    for index,entry in ipairs(entries) do
        local row = frame.rows[index]
        if not row then
            row = CreateFrame("Frame",nil,frame.content)
            row:SetWidth(366)
            row.title = heading(row,"")
            row.title:SetPoint("TOPLEFT",4,0)
            row.body = heading(row,"","GameFontHighlightSmall")
            row.body:SetPoint("TOPLEFT",row.title,"BOTTOMLEFT",0,-4)
            row.body:SetWidth(350)
            row.body:SetJustifyV("TOP")
            row.lootIcons = {}
            frame.rows[index] = row
        end
        row.title:SetText(entry[1])
        local color = entry[4]
        if color then
            row.title:SetTextColor(color[1],color[2],color[3])
        else
            row.title:SetTextColor(1,.82,0)
        end
        row.title:ClearAllPoints()
        row.title:SetPoint("TOPLEFT",row, "TOPLEFT",4,0)
        row.body:SetText(entry[2] or "")
        row.body:SetShown(entry[2] ~= nil)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT",0,y)
        local loot = entry[5] or {}
        for itemIndex,item in ipairs(loot) do
            local control = row.lootIcons[itemIndex] or makeLootIcon(row)
            row.lootIcons[itemIndex] = control
            control.item = item
            refreshLootIcon(control)
            control:ClearAllPoints()
            local col = (itemIndex-1)%lootIconsPerRow
            local line = math.floor((itemIndex-1)/lootIconsPerRow)
            control:SetPoint("TOPLEFT",entry[2] and row.body or row.title,"BOTTOMLEFT",
                col*(lootIconSize+lootIconGap),-6-line*(lootIconSize+lootIconGap))
            control:Show()
        end
        for itemIndex=#loot+1,#row.lootIcons do row.lootIcons[itemIndex]:Hide() end
        local height = entry[2] and math.max(39,row.body:GetStringHeight()+24) or 25
        row:SetHeight(height+math.ceil(#loot/lootIconsPerRow)*(lootIconSize+lootIconGap))
        row:Show()
        y = y-row:GetHeight()
    end
    for index=#entries+1,#frame.rows do
        frame.rows[index]:Hide()
    end
    frame.content:SetHeight(math.max(1,-y))
end

local recipePrefixes = {
    ["Pattern"]=true,["Plans"]=true,["Recipe"]=true,["Schematic"]=true,
    ["Formula"]=true,["Design"]=true,["Technique"]=true,
}

local lootViews = {"All Items","Boss Drops","Recipes & Patterns","Trash & Chests"}
local lootWidths = {76,88,119,100}

local function isRecipe(item)
    return recipePrefixes[item[2]:match("^([^:]+):")] == true
end

local function collectLootRows(bosses, view)
    local entries = {}
    if view == "All Items" then
        for index=2,#lootViews do
            for _, row in ipairs(collectLootRows(bosses,lootViews[index])) do
                entries[#entries+1] = row
            end
        end
        return entries
    end
    if view == "Recipes & Patterns" then
        local recipes, byID = {},{}
        for _, boss in ipairs(bosses) do
            for _, item in ipairs(boss[2] or {}) do
                if isRecipe(item) then
                    local recipe = byID[item[1]]
                    if not recipe then
                        recipe = {item[1],item[2],item[3],sources={}}
                        byID[item[1]] = recipe
                        recipes[#recipes+1] = recipe
                    end
                    recipe.sources[#recipe.sources+1] = boss[1]
                end
            end
        end
        table.sort(recipes,function(a,b) return a[2] < b[2] end)
        for _, recipe in ipairs(recipes) do
            recipe[4] = "Listed under: " .. table.concat(recipe.sources,", ")
        end
        if #recipes > 0 then
            entries[1] = {"Recipes & Patterns",("%d recipes. Hover an icon for its listed sources."):format(#recipes),[5]=recipes}
        end
        return entries
    end

    local miscellaneous = view == "Trash & Chests"
    for index,boss in ipairs(bosses) do
        if (boss.miscellaneous == true) == miscellaneous then
            local items = {}
            for _, item in ipairs(boss[2] or {}) do
                if not isRecipe(item) then items[#items+1] = item end
            end
            if #items > 0 then
                local color = not miscellaneous and bossColors[(index-1)%#bossColors+1] or nil
                entries[#entries+1] = {boss[1],[4]=color,[5]=items}
            end
        end
    end
    return entries
end

local function selectTab(tab)
    frame.tab = tab
    for key,control in pairs(frame.tabs) do control:SetEnabled(key ~= tab) end
    local showLootFilters = tab == "Loot" and not frame.raidGuide
    local x = 18
    for index, control in ipairs(frame.lootButtons) do
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT",x,-79-frame.choiceHeight)
        control:SetShown(showLootFilters)
        control:SetEnabled(lootViews[index] ~= frame.lootView)
        x = x + lootWidths[index] + 4
    end
    frame.scroll:ClearAllPoints()
    frame.scroll:SetPoint("TOPLEFT",18,-86-frame.choiceHeight-(showLootFilters and 26 or 0))
    frame.scroll:SetPoint("BOTTOMRIGHT",-33,48)
    local entries = {}
    if tab == "Directions" then
        local point = frame.point
        local info = safe(C_Map.GetMapInfo,point.mapID)
        entries = {
            {"Entrance",("%s  %.1f, %.1f"):format(info and info.name or "Zone",point.x*100,point.y*100)},
            {"From your location",frame.bearing and ("Head "..frame.bearing..". The line shows the direct bearing, so follow roads or passages where needed.")
                or "A direct bearing is unavailable from your current map. Use the entrance coordinates or open its zone."},
            {"Approach",blackrockApproaches[frame.guideName] or (frame.guide and frame.guide.approach) or point.detail or "Use the marked entrance or approach on the map."},
        }
    elseif tab == "Bosses" then
        for index, boss in ipairs(frame.bosses) do
            if not boss.miscellaneous then
                entries[#entries+1] = {boss[1],[4]=bossColors[(index-1)%#bossColors+1]}
            end
        end
        if #entries == 0 then entries[1] = {"Boss list unavailable for this instance."} end
    elseif tab == "Loot" then
        if frame.raidGuide then
            entries[1] = {"Item info coming soon"}
        else
            entries = collectLootRows(frame.bosses,frame.lootView)
            if #entries == 0 then entries[1] = {"No entries in " .. frame.lootView .. " for this instance."} end
        end
    else
        local faction = UnitFactionGroup("player")
        for _,quest in ipairs(frame.guide and frame.guide.quests or {}) do
            local requiredFaction = quest[3] or (quest[2]:find("Horde%.") and "Horde")
            if not requiredFaction or faction == requiredFaction then
                entries[#entries+1] = {quest[1],quest[2],[5]=quest.rewards}
            end
        end
        if #entries == 0 then entries[1] = {"Quest pickups unavailable for this instance."} end
    end
    rows(entries)
end

local function chooseGuide(name)
    frame.guideName = name
    frame.guide = atlas.instanceGuides[name]
    frame.raidGuide = (frame.guide and frame.guide.legacy == true)
        or (not frame.choices and frame.point.instanceAtlas == "Raid")
    frame.bosses = frame.guide and frame.guide.bosses or clientBosses(frame.point)
    frame.title:SetText(frame.choices and name or frame.point.name)
    for _, control in ipairs(frame.choiceButtons) do
        if control.guideName then control:SetEnabled(control.guideName ~= name) end
    end
    selectTab(frame.tab or "Directions")
end

local function positionGuide()
    local width,height = UIParent:GetSize()
    local halfWidth,halfHeight = frame:GetWidth()/2,frame:GetHeight()/2
    local saved = NexosAtlasDB.instanceGuidePosition
    local x,y
    if type(saved) == "table" and type(saved.x) == "number" and type(saved.y) == "number" then
        x,y = saved.x*width,saved.y*height
    else
        x,y = width-halfWidth-30,height/2
        if WorldMapFrame and WorldMapFrame:IsShown() then
            local mapRight = WorldMapFrame:GetRight()
            local _,mapCenterY = WorldMapFrame:GetCenter()
            local scale = WorldMapFrame:GetEffectiveScale()/UIParent:GetEffectiveScale()
            if mapRight and mapCenterY and mapRight*scale+16+frame:GetWidth() <= width then
                x,y = mapRight*scale+16+halfWidth,mapCenterY*scale-12
            end
        end
    end
    x = math.max(halfWidth,math.min(width-halfWidth,x))
    y = math.max(halfHeight,math.min(height-halfHeight,y))
    frame:ClearAllPoints()
    frame:SetPoint("CENTER",UIParent,"BOTTOMLEFT",x,y)
end

local function saveGuidePosition(self)
    self:StopMovingOrSizing()
    local x,y = self:GetCenter()
    local width,height = UIParent:GetSize()
    if x and y and width > 0 and height > 0 then
        NexosAtlasDB.instanceGuidePosition = {x=x/width,y=y/height}
    end
end

function atlas.OpenInstanceGuide(point, project, showZone, showBearing)
    if not frame then
        frame = CreateFrame("Frame","NexosAtlasInstanceGuide",UIParent,"BackdropTemplate")
        frame:SetSize(430,358)
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart",frame.StartMoving)
        frame:SetScript("OnDragStop",saveGuidePosition)
        frame:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=14,
            insets={left=4,right=4,top=4,bottom=4}})
        frame.title = heading(frame,"","GameFontNormalLarge")
        frame.title:SetPoint("TOPLEFT",18,-18)
        frame.title:SetWidth(365)
        local close = CreateFrame("Button",nil,frame,"UIPanelCloseButton")
        close:SetPoint("TOPRIGHT",-2,-2)
        frame.tabs,frame.rows = {},{}
        frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        frame:SetScript("OnEvent",function(self,_,itemID,success)
            if not success or not self:IsShown() or (self.tab ~= "Loot" and self.tab ~= "Quests") then return end
            for _, row in ipairs(self.rows) do
                for _, control in ipairs(row.lootIcons) do
                    if control:IsVisible() and (control.item[1] == itemID or type(control.item[1])=="string") then
                        refreshLootIcon(control)
                    end
                end
            end
        end)
        for index,name in ipairs({"Directions","Bosses","Loot","Quests"}) do
            local tab = button(frame,name,92,function() selectTab(name) end)
            tab:SetPoint("TOPLEFT",18+(index-1)*98,-49)
            frame.tabs[name] = tab
        end
        frame.choiceButtons = {}
        for index=1,5 do
            local choice = button(frame,"",126,function(self) chooseGuide(self.guideName) end)
            choice:SetPoint("TOPLEFT",18+((index-1)%3)*130,-79-math.floor((index-1)/3)*26)
            frame.choiceButtons[index] = choice
        end
        frame.lootButtons = {}
        for index,name in ipairs(lootViews) do
            frame.lootButtons[index] = button(frame,name,lootWidths[index],function()
                frame.lootView = name
                selectTab("Loot")
            end)
        end
        frame.scroll = CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
        frame.scroll:SetPoint("TOPLEFT",18,-86)
        frame.scroll:SetPoint("BOTTOMRIGHT",-33,48)
        frame.content = CreateFrame("Frame",nil,frame.scroll)
        frame.content:SetWidth(370)
        frame.scroll:SetScrollChild(frame.content)
        local zone = button(frame,"Open entrance map",137,function() frame.showZone(frame.point) end)
        zone:SetPoint("BOTTOMLEFT",18,15)
        frame.waypoint = button(frame,"Set entrance waypoint",150,function()
            local target = frame.point
            local waypoint = safe(UiMapPoint and UiMapPoint.CreateFromCoordinates,target.mapID,target.x,target.y)
            if waypoint then
                C_Map.SetUserWaypoint(waypoint)
                startNavigation(target,frame.project)
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                end
            end
        end)
        frame.waypoint:SetPoint("LEFT",zone,"RIGHT",8,0)
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1] = frame:GetName() end
    end
    frame.point,frame.showZone,frame.project = point,showZone,project
    frame.tab = "Directions"
    frame.lootView = lootViews[1]
    frame.choices = guideGroups[point.name]
    local count = frame.choices and #frame.choices or 0
    for index, control in ipairs(frame.choiceButtons) do
        local choice = frame.choices and frame.choices[index]
        control.guideName = choice and choice[2]
        if choice then control:SetText(choice[1]) end
        control:SetShown(choice ~= nil)
    end
    frame.choiceHeight = math.ceil(count/3)*26
    local first = frame.choices and frame.choices[groupDefaults[point.name] or 1]
    local player,bearing = playerRoute(point,project)
    frame.bearing = bearing
    showBearing(bearing and player or nil,point)
    frame.waypoint:SetShown(C_Map.SetUserWaypoint ~= nil and UiMapPoint ~= nil
        and safe(C_Map.CanSetUserWaypointOnMap,point.mapID) == true)
    positionGuide()
    frame:Show()
    chooseGuide(first and first[2] or guideAliases[point.name] or point.name)
end
