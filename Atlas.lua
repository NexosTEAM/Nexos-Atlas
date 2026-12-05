local _, atlas = ...
local artwork = "Interface\\AddOns\\NexosAtlas\\Art\\"
local transportArt = {boat="Boat",zeppelin="Zeppelin",tram="Tram"}
local raidNames = {
    ["Onyxia's Lair"]=true, ["Zul'Gurub"]=true, ["Ahn'Qiraj Gates"]=true,
    Naxxramas=true, ["Molten Core"]=true, ["Blackwing Lair"]=true,
    ["Ruins of Ahn'Qiraj"]=true, ["Temple of Ahn'Qiraj"]=true,
}
local function isCapital(mapID)
    for _, city in ipairs(atlas.cities) do
        if city[2] == mapID then return true end
    end
    return false
end

local layerIcons = {}
for _, layer in ipairs(atlas.layers) do
    layerIcons[layer[1]] = "Interface\\Icons\\" .. layer[3]
end

local function call(api, ...)
    if type(api) ~= "function" then return end
    local ok, a, b, c, d = pcall(api, ...)
    if ok then return a, b, c, d end
end

local function project(point, mapID)
    if point.mapID == mapID then return point.x, point.y end
    local left, right, top, bottom = call(C_Map.GetMapRectOnMap, point.mapID, mapID)
    if left and right and top and bottom then
        local x = left + (right-left)*point.x
        local y = top + (bottom-top)*point.y
        if x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x,y end
    end
end

local function locations(mapID)
    local list, seen = {}, {}
    local function add(kind, name, source, x, y, detail, destination, icon, instanceAtlas)
        if not (source and x and y and name) then return end
        local key = kind .. ":" .. name
        if seen[key] and kind ~= "boat" and kind ~= "zeppelin" then return end
        seen[key] = true
        list[#list+1] = {
            kind=kind, name=name, mapID=source, x=x, y=y,
            detail=detail, destination=destination, icon=icon, instanceAtlas=instanceAtlas,
        }
    end
    if not isCapital(mapID) then
        for _, city in ipairs(atlas.cities) do
            add("city",city[1],city[2],city[3],city[4],city[5],nil,
                artwork .. city[1]:gsub(" ",""))
        end
    end
    for _, route in ipairs(atlas.routes) do
        local a,b = route[2],route[3]
        local icon = artwork .. transportArt[route[1]]
        add(route[1],a[1] .. " to " .. b[1],a[2],a[3],a[4],nil,b,icon)
        add(route[1],b[1] .. " to " .. a[1],b[2],b[3],b[4],nil,a,icon)
    end
    local zoneMaps = call(C_Map.GetMapChildrenInfo,mapID,3,false) or {}
    local function addZone(zone)
        if not isCapital(zone.mapID) and not isCapital(mapID) then
            add("zone",zone.name,zone.mapID,.5,.5)
        end
    end
    for _, zone in ipairs(zoneMaps) do addZone(zone) end
    if mapID == 1415 then
        for _, zone in ipairs({{1433,"Redridge Mountains"},{1435,"Swamp of Sorrows"}}) do
            local info = call(C_Map.GetMapInfo,zone[1])
            addZone({mapID=zone[1],name=info and info.name or zone[2]})
        end
    end
    for _, site in ipairs(atlas.instanceSites) do
        local alternateApproach = (mapID == 1428 and site[1] == "Blackrock Mountain")
            or (mapID == 1427 and site[1] == "Blackrock raids")
        if not alternateApproach then
            add("instance",site[1],site[2],site[3],site[4],site[6],nil,nil,site[5] or "Dungeon")
        end
        if mapID == 1428 and site[1] == "Blackrock raids" then
            add("instance","Blackrock Mountain",site[2],site[3],site[4],
                "Southern approach to the Blackrock dungeons.",nil,nil,"Dungeon")
        elseif mapID == 1427 and site[1] == "Blackrock Mountain" then
            add("instance","Blackrock raids",site[2],site[3],site[4],
                "Northern approach to the Blackrock raids.",nil,nil,"Raid")
        end
    end
    local function instances(source)
        if not C_AreaPoiInfo then return end
        local ids = call(C_AreaPoiInfo.GetAreaPOIsForMap or C_AreaPoiInfo.GetAreaPOIForMap,source) or {}
        for _, id in ipairs(ids) do
            local info = call(C_AreaPoiInfo.GetAreaPOIInfo,source,id)
            local pos = info and info.position
            local icon = info and info.atlasName
            if pos and (icon == "Dungeon" or icon == "Raid") then
                local duplicate = false
                for _, site in ipairs(atlas.instanceSites) do
                    if site[1] == info.name or (site[2] == source and (site[5] or "Dungeon") == icon
                        and math.abs(site[3]-pos.x) < .025 and math.abs(site[4]-pos.y) < .025) then
                        duplicate = true
                        break
                    end
                end
                if not duplicate then
                    add("instance",info.name,source,pos.x,pos.y,info.description,nil,nil,icon)
                end
            end
        end
    end
    instances(mapID)
    for _, zone in ipairs(zoneMaps) do instances(zone.mapID) end
    local function flights(source)
        local nodes = C_TaxiMap and call(C_TaxiMap.GetTaxiNodesForMap,source) or {}
        for _, node in ipairs(nodes) do
            local pos = node.position
            if pos then
                local reachable = Enum and Enum.FlightPathState and node.state == Enum.FlightPathState.Current
                local undiscovered = Enum and Enum.FlightPathState and node.state == Enum.FlightPathState.Unreachable
                add("flight",node.name,source,pos.x,pos.y,reachable and "Current flight stop" or
                    (undiscovered and "Unavailable from your current location" or nil))
            end
        end
    end
    flights(mapID)
    for _, zone in ipairs(zoneMaps) do flights(zone.mapID) end
    return list
end

local world, panel, selectedRoute
local worldTerrain
local setPanelMap
local function numberOfPixels(surface, x, y)
    return x*surface:GetWidth(), -y*surface:GetHeight()
end

local function drawRoute(surface, mapID)
    if not surface.routeLine and surface.CreateLine then
        surface.routeLine = surface:CreateLine(nil,"ARTWORK")
        surface.routeLine:SetThickness(2)
        surface.routeLine:SetColorTexture(1,.75,.22,.85)
    end
    local line = surface.routeLine
    if not line then return end
    line:Hide()
    local route = selectedRoute
    if not route then return end
    if not mapID or not route[1] then return end
    local fromX,fromY = project(route[1],mapID)
    local toX,toY = project(route[2],mapID)
    if not (fromX and toX) then return end
    local startX,startY = numberOfPixels(surface,fromX,fromY)
    local endX,endY = numberOfPixels(surface,toX,toY)
    line:SetStartPoint("TOPLEFT",startX,startY)
    line:SetEndPoint("TOPLEFT",endX,endY)
    line:Show()
end

local routeTicker
local function refreshRouteLines()
    local showWorld = world and world:IsVisible()
    local showPanel = panel and panel:IsVisible()
    if not (showWorld or showPanel) then return end
    if selectedRoute and selectedRoute.tracksPlayer then
        selectedRoute[1] = atlas.GetPlayerMapPoint()
    end
    if showWorld then drawRoute(world,world.mapID) end
    if showPanel then drawRoute(panel.surface,panel.surface.mapID) end
end

local function selectRoute(route)
    selectedRoute = route
    if routeTicker then
        routeTicker:Cancel()
        routeTicker = nil
    end
    if route and route.tracksPlayer then
        routeTicker = C_Timer.NewTicker(.15,refreshRouteLines)
    end
    refreshRouteLines()
end

local function makePin(surface)
    local pin = CreateFrame("Button",nil,surface)
    pin.icon = pin:CreateTexture(nil,"ARTWORK")
    pin.icon:SetAllPoints()
    pin.caption = pin:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    pin.caption:SetPoint("TOP",pin,"BOTTOM",0,-2)
    pin.caption:SetShadowOffset(.75,-.75)
    pin.caption:SetJustifyH("CENTER")
    pin.caption:SetJustifyV("MIDDLE")
    pin.caption:SetWordWrap(false)
    pin.caption:SetNonSpaceWrap(false)
    pin.caption:SetMaxLines(2)
    pin.baseFont = pin.caption:GetFont()
    pin:SetScript("OnEnter",function(self)
        local point = self.point
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        if point.destination then
            local kind = point.kind == "boat" and "Boat" or point.kind == "zeppelin" and "Zeppelin" or "Tram"
            GameTooltip:AddLine(kind .. ": " .. point.name,1,.84,.47, true)
        else
            GameTooltip:AddLine(point.name,1,.84,.47,true)
        end
        if point.detail then GameTooltip:AddLine(point.detail,1,1,1,true) end
        if point.kind == "instance" then
            GameTooltip:AddLine("Click for directions and instance details",.67,.84,1,true)
            if selectedRoute and selectedRoute[2].name == point.name then
                GameTooltip:AddLine("Right-click to hide the direction line",.67,.84,1,true)
            end
        end
        if point.kind == "zone" and panel and surface == panel.surface then
            GameTooltip:AddLine("Click to open zone map",.7,.8,.9)
        end
        if point.destination then
            GameTooltip:AddLine("Click to highlight the route",.7,.8,.9)
        end
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave",function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    pin:SetScript("OnClick",function(self, mouseButton)
        local point = self.point
        if mouseButton == "RightButton" then
            if point.kind == "instance" and selectedRoute and selectedRoute[2].name == point.name then
                selectRoute(nil)
                if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            end
            return
        end
        if (point.kind == "city" or point.kind == "zone") and panel and surface == panel.surface then
            setPanelMap(point.mapID)
            return
        end
        if point.kind == "instance" then
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            atlas.OpenInstanceGuide(point,project,function(entrance)
                if panel and surface == panel.surface then
                    setPanelMap(entrance.mapID)
                elseif WorldMapFrame then
                    WorldMapFrame:SetMapID(entrance.mapID)
                end
            end,function(player,entrance)
                selectRoute({[1]=player,[2]=entrance,tracksPlayer=true})
            end)
            return
        end
        local target = point.destination
        if not target then return end
        if selectedRoute and not selectedRoute.tracksPlayer and selectedRoute[1].name == point.name then
            selectRoute(nil)
        else
            selectRoute({point,{mapID=target[2],x=target[3],y=target[4]}})
        end
    end)
    return pin
end

local function setPinTexture(pin, point)
    local atlasName
    if point.kind == "instance" then
        atlasName = point.instanceAtlas or (raidNames[point.name] and "Raid" or "Dungeon")
    elseif point.kind == "flight" then
        atlasName = "TaxiNode_Neutral"
    end
    if atlasName and C_Texture and call(C_Texture.GetAtlasInfo,atlasName) then
        pin.icon:SetAtlas(atlasName,false)
    else
        local fallback = point.kind == "instance" and artwork .. atlasName
        pin.icon:SetTexture(point.icon or fallback or layerIcons[point.kind])
        pin.icon:SetTexCoord(0,1,0,1)
    end
    pin.icon:SetShown(point.kind ~= "zone")
end

local zoneCaptionOffsets = {{0,0},{0,.16},{0,-.16},{.15,0},{-.15,0}}

local function placeCaptions(surface, mapID, labels, occupied)
    local mapWidth, mapHeight = surface:GetWidth(),surface:GetHeight()
    for _, label in ipairs(labels) do
        local pin, point = label.pin,label.pin.point
        local caption = pin.caption
        local captionText = point.kind == "zone" and point.name == "The Hinterlands"
            and "Hinterlands" or point.name
        caption:ClearAllPoints()
        caption:SetTextColor(1,.9,.68)
        caption:SetText(captionText)
        if point.kind == "city" then
            if pin.baseFont then caption:SetFont(pin.baseFont,9,"OUTLINE") end
            local yOffset = point.mapID == 1453 and -7 or point.mapID == 1454 and -9 or 8
            caption:SetPoint("TOP",pin,"BOTTOM",0,yOffset)
            caption:Show()
            local halfWidth = caption:GetStringWidth()/2+2
            local top = label.y-pin:GetHeight()/2+yOffset
            occupied[#occupied+1] = {label.x-halfWidth,label.x+halfWidth,top-12,top}
        else
            local left,right,top,bottom = call(C_Map.GetMapRectOnMap,point.mapID,mapID)
            pin:Hide()
            if left and right and top and bottom then
                local minX,maxX = math.max(0,left*mapWidth),math.min(mapWidth,right*mapWidth)
                local minY,maxY = math.max(-mapHeight,-bottom*mapHeight),math.min(0,-top*mapHeight)
                local zoneWidth,zoneHeight = maxX-minX,maxY-minY
                local preferredY = label.y
                if point.mapID == 1450 then -- Moonglade
                    preferredY = preferredY + math.min(10,zoneHeight*.27)
                end
                local best
                local first,second = captionText:match("^(.+) (%S+)$")
                local function consider(width,height,text,size)
                    if width > zoneWidth or height > zoneHeight then return end
                    for _, offset in ipairs(zoneCaptionOffsets) do
                        local x = math.max(minX+width/2,math.min(maxX-width/2,label.x+offset[1]*zoneWidth))
                        local y = math.max(minY+height/2,math.min(maxY-height/2,preferredY+offset[2]*zoneHeight))
                        local box = {x-width/2,x+width/2,y-height/2,y+height/2}
                        local overlap = 0
                        for _, used in ipairs(occupied) do
                            overlap = overlap + math.max(0,math.min(box[2],used[2])-math.max(box[1],used[1]))
                                * math.max(0,math.min(box[4],used[4])-math.max(box[3],used[3]))
                        end
                        local score = overlap*4 + math.abs(x-label.x)+math.abs(y-preferredY)+(10-size)*5
                        if text ~= captionText then score = score+3 end
                        if not best or score < best.score then
                            best = {x=x,y=y,width=width,height=height,text=text,size=size,score=score,box=box}
                        end
                    end
                end
                for size=10,7,-1 do
                    if pin.baseFont then caption:SetFont(pin.baseFont,size,"OUTLINE") end
                    caption:SetText(captionText)
                    consider(caption:GetStringWidth()+2,size+3,captionText,size)
                    if first then
                        caption:SetText(first)
                        local firstWidth = caption:GetStringWidth()
                        caption:SetText(second)
                        consider(math.max(firstWidth,caption:GetStringWidth())+2,size*2+3,
                            first.."\n"..second,size)
                    end
                    if best and best.score == 0 then break end
                end
                if best then
                    if pin.baseFont then caption:SetFont(pin.baseFont,best.size,"OUTLINE") end
                    caption:SetText(best.text)
                    pin:ClearAllPoints()
                    pin:SetPoint("CENTER",surface,"TOPLEFT",best.x,best.y)
                    pin:SetSize(best.width,best.height)
                    caption:SetPoint("CENTER",pin,"CENTER")
                    caption:Show()
                    pin:Show()
                    occupied[#occupied+1] = best.box
                end
            end
        end
    end
end

local function render(surface,mapID)
    surface.mapID = mapID
    surface.pins = surface.pins or {}
    local count, occupied = 0, {}
    local labels, obstacles = {}, {}
    if mapID and surface:GetWidth() > 0 then
        local points = locations(mapID)
        for _, point in ipairs(points) do
            local enabled = NexosAtlasDB.layers[point.kind] ~= false
            local x,y = project(point,mapID)
            if enabled and x and y then
                local px,py = numberOfPixels(surface,x,y)
                if point.kind == "city" then py = py + 11 end
                local cell = point.kind .. math.floor(px/12) .. ":" .. math.floor(py/12)
                if occupied[cell] and (point.destination or point.kind == "instance") then
                    local offset = occupied[cell]
                    occupied[cell] = offset+1
                    if point.kind == "instance" and
                        (point.name == "Blackrock Mountain" or point.name == "Blackrock raids") then
                        px = px+offset*15
                    else
                        px,py = px+offset*9,py+offset*7
                    end
                elseif not occupied[cell] then
                    occupied[cell] = 1
                end
                count = count+1
                local pin = surface.pins[count] or makePin(surface)
                surface.pins[count] = pin
                pin.point = point
                if point.kind == "instance" then
                    pin:RegisterForClicks("LeftButtonUp","RightButtonUp")
                else
                    pin:RegisterForClicks("LeftButtonUp")
                end
                local size = point.kind == "city" and (surface == world and 40 or 38)
                    or point.destination and 22 or 13
                pin:SetSize(size,size)
                pin:ClearAllPoints()
                pin:SetPoint("CENTER",surface,"TOPLEFT",px,py)
                setPinTexture(pin,point)
                pin.caption:Hide()
                if point.kind == "city" or point.kind == "zone" then
                    labels[#labels+1] = {pin=pin,x=px,y=py}
                end
                if point.kind ~= "zone" then
                    local radius = size/2 + 1
                    obstacles[#obstacles+1] = {px-radius,px+radius,py-radius,py+radius}
                end
                pin:SetFrameLevel(surface:GetFrameLevel() + (point.kind == "city" and 1
                    or point.kind == "zone" and 2 or point.kind == "instance" and 4 or 3))
                pin:EnableMouse(point.kind ~= "zone" or (panel and surface == panel.surface) or false)
                pin:Show()
            end
        end
    end
    placeCaptions(surface,mapID,labels,obstacles)
    for i=count+1,#surface.pins do surface.pins[i]:Hide() end
    if mapID then drawRoute(surface,mapID) end
end

local hiddenCapitalRegions = {}

local function restoreCapitalPins()
    for region, alpha in pairs(hiddenCapitalRegions) do
        if region:GetAlpha() == 0 then region:SetAlpha(alpha) end
        hiddenCapitalRegions[region] = nil
    end
end

local function refreshCapitalPins(mapID)
    if InCombatLockdown() then return end
    restoreCapitalPins()
    if not mapID or NexosAtlasDB.layers.city == false or isCapital(mapID)
        or not WorldMapFrame.EnumeratePinsByTemplate then return end

    local capitalNames = {}
    local function remember(name)
        if type(name) == "string" then capitalNames[name:lower():gsub("^the ","")] = true end
    end
    for _, city in ipairs(atlas.cities) do
        if project({mapID=city[2],x=city[3],y=city[4]},mapID) then
            local info = call(C_Map.GetMapInfo,city[2])
            remember(city[1])
            remember(info and info.name)
        end
    end

    local function capitalName(name)
        return type(name) == "string" and capitalNames[name:lower():gsub("^the ","")]
    end

    local function suppress(region)
        if not hiddenCapitalRegions[region] then
            hiddenCapitalRegions[region] = region:GetAlpha()
            region:SetAlpha(0)
        end
    end

    local function inspect(pin)
        if not pin:IsShown() then return end
        local info = pin.poiInfo or pin.mapLink
        local linked = call(pin.GetLinkedUIMapID,pin) or pin.linkedUiMapID
            or (info and info.linkedUiMapID)
        local name = info and (info.name or info.areaName)
        if not (isCapital(linked) or capitalName(name)) then
            local displayName = pin.GetDisplayName
            local baseDisplayName = MapCanvasPinMixin and MapCanvasPinMixin.GetDisplayName
            -- The base mixin deliberately asserts when called without an override.
            if not displayName or displayName == baseDisplayName
                or not capitalName(call(displayName,pin)) then return end
        end

        -- Pin alpha is managed by map zoom. Suppress the rendered regions
        -- as well, so zoom can update the pin without restoring its artwork.
        suppress(pin)
        if pin.GetRegions then
            for _, region in ipairs({pin:GetRegions()}) do
                if region:IsObjectType("Texture") then suppress(region) end
            end
        end
        for _, texture in pairs({pin.Texture,pin.Icon,pin.icon,pin.HighlightTexture}) do
            if texture and texture.IsObjectType and texture:IsObjectType("Texture") then
                suppress(texture)
            end
        end
    end

    if WorldMapFrame.ExecuteOnAllPins then
        WorldMapFrame:ExecuteOnAllPins(inspect)
    else
        for _, template in ipairs({"MapLinkPinTemplate","AreaPOIPinTemplate","WorldMapPOIPinTemplate"}) do
            for pin in WorldMapFrame:EnumeratePinsByTemplate(template) do inspect(pin) end
        end
    end
end

local function refreshTerrain(mapID)
    if WorldMapFrame.EnumeratePinsByTemplate then
        for pin in WorldMapFrame:EnumeratePinsByTemplate("MapExplorationPinTemplate") do
            worldTerrain:SetFrameLevel(pin:GetFrameLevel())
            if world:GetFrameLevel() <= worldTerrain:GetFrameLevel() then
                world:SetFrameLevel(worldTerrain:GetFrameLevel()+1)
            end
            break
        end
    end
    atlas.DrawRevealedTerrain(worldTerrain,mapID,false)
end

local refreshWorld
local worldRefreshQueued
local terrainDirty = true

local function queueWorldRefresh()
    if worldRefreshQueued then return end
    worldRefreshQueued = true
    C_Timer.After(0,function()
        worldRefreshQueued = false
        refreshWorld()
    end)
end

local resizeTimer
local resizeDeadline = 0
local function finishResize()
    local remaining = resizeDeadline - GetTime()
    if remaining > 0 then
        resizeTimer = C_Timer.NewTimer(remaining,finishResize)
        return
    end
    resizeTimer = nil
    queueWorldRefresh()
end

local function scheduleResize()
    resizeDeadline = GetTime() + .10
    if not resizeTimer then resizeTimer = C_Timer.NewTimer(.10,finishResize) end
end

refreshWorld = function()
    if not WorldMapFrame or not WorldMapFrame:IsShown() then return end
    local canvas = call(WorldMapFrame.GetCanvas,WorldMapFrame)
    if not canvas then return end
    if not world then
        worldTerrain = CreateFrame("Frame",nil,canvas)
        worldTerrain:SetAllPoints(canvas)
        world = CreateFrame("Frame",nil,canvas)
        world:SetAllPoints(canvas)
        world:SetScript("OnSizeChanged",scheduleResize)
    end
    world:Show()
    local mapID = WorldMapFrame:GetMapID()
    local width,height = world:GetSize()
    local mapChanged = mapID ~= world.mapID
    local sizeChanged = width ~= world.layoutWidth or height ~= world.layoutHeight
    if mapChanged or sizeChanged or terrainDirty then
        refreshTerrain(mapID)
        terrainDirty = false
    end
    if mapChanged or sizeChanged or world.pinsDirty then
        render(world,mapID)
        world.layoutWidth,world.layoutHeight = width,height
        world.pinsDirty = false
    end
    refreshCapitalPins(mapID)
end

local function paint(surface,mapID)
    surface.tiles = surface.tiles or {}
    for _, tile in ipairs(surface.tiles) do tile:Hide() end
    local layers = call(C_Map.GetMapArtLayers,mapID)
    local layerIndex = layers and #layers or 0
    local layer = layers and layers[layerIndex]
    if not layer or not (layer.tileWidth and layer.tileHeight and layer.layerWidth and layer.layerHeight) then return end
    if layer.tileWidth <= 0 or layer.tileHeight <= 0 or layer.layerWidth <= 0 or layer.layerHeight <= 0 then return end
    local textures = call(C_Map.GetMapArtLayerTextures,mapID,layerIndex) or {}
    local columns = math.ceil(layer.layerWidth/layer.tileWidth)
    for i, file in ipairs(textures) do
        local col,row = (i-1)%columns,math.floor((i-1)/columns)
        local width = math.min(layer.tileWidth,layer.layerWidth-col*layer.tileWidth)
        local height = math.min(layer.tileHeight,layer.layerHeight-row*layer.tileHeight)
        if width > 0 and height > 0 then
            local tile = surface.tiles[i] or surface:CreateTexture(nil,"BACKGROUND")
            surface.tiles[i] = tile
            tile:SetTexture(file)
            tile:SetTexCoord(0,width/layer.tileWidth,0,height/layer.tileHeight)
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT",surface,"TOPLEFT",
                col*layer.tileWidth/layer.layerWidth*surface:GetWidth(),
                -row*layer.tileHeight/layer.layerHeight*surface:GetHeight())
            tile:SetSize(width/layer.layerWidth*surface:GetWidth(),height/layer.layerHeight*surface:GetHeight())
            tile:Show()
        end
    end
end

local function selector(parent,text,x,y,action,w)
    local button = CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    button:SetSize(w or 72,22)
    button:SetPoint("TOPLEFT",x,y)
    button:SetText(text)
    button:SetScript("OnClick",action)
    return button
end

setPanelMap = function(mapID)
    panel.mapID = mapID
    local info = call(C_Map.GetMapInfo,mapID)
    panel.title:SetText(info and info.name or "Nexos Atlas")
    paint(panel.surface,mapID)
    atlas.DrawRevealedTerrain(panel.surface,mapID,true)
    render(panel.surface,mapID)
end

local function togglePanel()
    if panel and panel:IsShown() then panel:Hide(); return end
    if not panel then
        panel = CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
        panel:SetSize(490,468)
        panel:SetPoint("CENTER",UIParent,"CENTER",225,0)
        panel:SetFrameStrata("DIALOG")
        panel:SetClampedToScreen(true)
        panel:SetMovable(true)
        panel:EnableMouse(true)
        panel:RegisterForDrag("LeftButton")
        panel:SetScript("OnDragStart",panel.StartMoving)
        panel:SetScript("OnDragStop",panel.StopMovingOrSizing)
        panel:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=24})
        panel.title = panel:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
        panel.title:SetPoint("TOP",0,-12)
        local close = CreateFrame("Button",nil,panel,"UIPanelCloseButton")
        close:SetPoint("TOPRIGHT",-2,-2)
        close:SetScript("OnClick",function() panel:Hide() end)
        selector(panel,"Kalimdor",14,-38,function() setPanelMap(1414) end,78)
        selector(panel,"Eastern Kingdoms",95,-38,function() setPanelMap(1415) end,127)
        selector(panel,"Current zone",225,-38,function()
            local mapID = call(C_Map.GetBestMapForUnit,"player")
            if mapID then setPanelMap(mapID) end
        end,98)
        panel.surface = CreateFrame("Frame",nil,panel)
        panel.surface:SetSize(462,357)
        panel.surface:SetPoint("TOPLEFT",14,-66)
        for i,layer in ipairs(atlas.layers) do
            local key,label = layer[1],layer[2]
            local checkbox = CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
            checkbox:SetSize(18,18)
            checkbox:SetPoint("BOTTOMLEFT",12+(i-1)*67,11)
            checkbox:SetChecked(NexosAtlasDB.layers[key] ~= false)
            local caption = checkbox:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            caption:SetPoint("LEFT",checkbox,"RIGHT",0,0)
            caption:SetText(label)
            checkbox:SetScript("OnClick",function(self)
                NexosAtlasDB.layers[key] = self:GetChecked() and true or false
                render(panel.surface,panel.mapID)
                if world then world.pinsDirty = true end
                queueWorldRefresh()
            end)
        end
    end
    panel:Show()
    setPanelMap(panel.mapID or call(C_Map.GetBestMapForUnit,"player") or 1414)
end

local taxiButton
local function attachTaxi()
    local taxi = TaxiFrame or FlightMapFrame
    if not taxi or taxiButton then return end
    taxiButton = selector(taxi,"Nexos Atlas",17,-25,togglePanel,94)
    taxiButton:SetFrameLevel(taxi:GetFrameLevel()+15)
    taxi:HookScript("OnHide",function()
        if panel then panel:Hide() end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("TAXIMAP_OPENED")
events:RegisterEvent("MAP_EXPLORATION_UPDATED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent",function(_,event)
    if event == "TAXIMAP_OPENED" then
        C_Timer.After(0,attachTaxi)
        return
    end
    if event == "MAP_EXPLORATION_UPDATED" then
        terrainDirty = true
        queueWorldRefresh()
        if panel and panel:IsShown() then
            atlas.DrawRevealedTerrain(panel.surface,panel.mapID,true)
        end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if WorldMapFrame and WorldMapFrame:IsShown() then
            refreshCapitalPins(WorldMapFrame:GetMapID())
        else
            restoreCapitalPins()
        end
        return
    end
    NexosAtlasDB = type(NexosAtlasDB) == "table" and NexosAtlasDB or {}
    NexosAtlasDB.observedTerrain = type(NexosAtlasDB.observedTerrain) == "table" and NexosAtlasDB.observedTerrain or {}
    NexosAtlasDB.layers = type(NexosAtlasDB.layers) == "table" and NexosAtlasDB.layers or {}
    SLASH_NEXOSATLAS1 = "/nexosatlas"
    SlashCmdList.NEXOSATLAS = togglePanel
    if WorldMapFrame then
        WorldMapFrame:HookScript("OnShow",function()
            terrainDirty = true
            if world then world.pinsDirty = true end
            queueWorldRefresh()
        end)
        WorldMapFrame:HookScript("OnHide",function()
            if not InCombatLockdown() then restoreCapitalPins() end
        end)
        local capitalRefreshQueued
        if WorldMapFrame.AcquirePin then
            hooksecurefunc(WorldMapFrame,"AcquirePin",function(_, template, info)
                if type(info) ~= "table" then return end
                local name = info.name or info.areaName
                if template ~= "MapLinkPinTemplate" and template ~= "AreaPOIPinTemplate"
                    and (type(name) ~= "string" or not name:lower():find("undercity",1,true)) then return end
                if capitalRefreshQueued then return end
                capitalRefreshQueued = true
                C_Timer.After(0,function()
                    capitalRefreshQueued = false
                    if WorldMapFrame:IsShown() then refreshCapitalPins(WorldMapFrame:GetMapID()) end
                end)
            end)
        end
        if WorldMapFrame.SetMapID then
            hooksecurefunc(WorldMapFrame,"SetMapID",queueWorldRefresh)
        end
    end
    attachTaxi()
end)
