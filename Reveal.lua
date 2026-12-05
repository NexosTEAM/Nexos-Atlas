local _, atlas = ...

local function powerOfTwo(size)
    local result = 1
    while result < size do result = result * 2 end
    return result
end

function atlas.DrawRevealedTerrain(surface, mapID, includeExplored)
    local textures = surface.revealTextures or {}
    surface.revealTextures = textures
    local layers = mapID and C_Map.GetMapArtLayers(mapID)
    local layer = layers and layers[1]
    local artID = mapID and C_Map.GetMapArtID and C_Map.GetMapArtID(mapID)
    local cache = NexosAtlasDB.observedTerrain
    local observed
    if artID then
        cache[artID] = type(cache[artID]) == "table" and cache[artID] or {}
        observed = cache[artID]
    end
    local explored = mapID and C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures(mapID)
    local count = 0

    if layer and layer.layerWidth > 0 and layer.layerHeight > 0
        and layer.tileWidth > 0 and layer.tileHeight > 0 then
        local xScale = surface:GetWidth() / layer.layerWidth
        local yScale = surface:GetHeight() / layer.layerHeight
        local function draw(width, height, x, y, fileAt)
            local columns = math.ceil(width / layer.tileWidth)
            local rows = math.ceil(height / layer.tileHeight)
            for row = 0, rows - 1 do
                for col = 0, columns - 1 do
                    local fileID = fileAt(row * columns + col + 1)
                    if fileID then
                        local tileWidth = math.min(layer.tileWidth, width - col * layer.tileWidth)
                        local tileHeight = math.min(layer.tileHeight, height - row * layer.tileHeight)
                        count = count + 1
                        local texture = textures[count] or surface:CreateTexture(nil, "ARTWORK")
                        textures[count] = texture
                        texture:ClearAllPoints()
                        texture:SetPoint("TOPLEFT", surface, "TOPLEFT",
                            (x + col * layer.tileWidth) * xScale, -(y + row * layer.tileHeight) * yScale)
                        texture:SetSize(tileWidth * xScale, tileHeight * yScale)
                        if texture.atlasFileID ~= fileID then
                            texture:SetTexture(fileID, nil, nil, "TRILINEAR")
                            texture.atlasFileID = fileID
                        end
                        texture:SetTexCoord(0, tileWidth / powerOfTwo(tileWidth),
                            0, tileHeight / powerOfTwo(tileHeight))
                        texture:Show()
                    end
                end
            end
        end

        local function key(w,h,x,y)
            return w .. ":" .. h .. ":" .. x .. ":" .. y
        end
        local known = {}
        for _, piece in ipairs(explored or {}) do
            local w,h,x,y = piece.textureWidth,piece.textureHeight,piece.offsetX,piece.offsetY
            if w and h and x and y and piece.fileDataIDs then
                local pieceKey = key(w,h,x,y)
                known[pieceKey] = true
                if observed then
                    local copy = {w,h,x,y}
                    for _, fileID in ipairs(piece.fileDataIDs) do
                        copy[#copy+1] = fileID
                    end
                    observed[pieceKey] = copy
                end
                if includeExplored then
                    draw(w,h,x,y,function(index) return piece.fileDataIDs[index] end)
                end
            end
        end
        local function drawMissing(piece)
            local w,h,x,y = piece[1],piece[2],piece[3],piece[4]
            local pieceKey = key(w,h,x,y)
            if not known[pieceKey] then
                draw(w,h,x,y,function(index) return piece[4+index] end)
                known[pieceKey] = true
            end
        end
        for _, piece in pairs(observed or {}) do drawMissing(piece) end
        for _, piece in ipairs(artID and atlas.fullTerrain[artID] or {}) do
            drawMissing(piece)
        end
    end

    for index = count + 1, #textures do textures[index]:Hide() end
end
