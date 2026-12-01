-- Row tooltip preview: quest objectives, party members, campaign / quest-line
-- progress, achievements and perks activities.
--
-- Uses an addon-owned tooltip, never GameTooltip: GameTooltip's widget pools
-- are shared with Area-POI tooltips, and anything this addon builds there runs
-- tainted. Plain SetText/AddLine only; never SetHyperlink or other data setters.
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local Secret = addonTable.Secret
local RowPreview = {}
addonTable.RowPreview = RowPreview

-- getQuestObjectives is the tracker's per-pass cached reader (QuestModel), so the
-- preview shows the same last-readable values as the rows themselves.
-- Returns { Show = function(row), Hide = function() }.
function RowPreview.New(getQuestObjectives)
    -- Read-only local facades: Blizzard's globals are never modified.
    local C_QuestLog = Secret.QueryAPI(_G.C_QuestLog)
    C_QuestLog.GetQuestObjectives = getQuestObjectives
    local C_Map = Secret.QueryAPI(_G.C_Map)
    local C_CampaignInfo = Secret.QueryAPI(_G.C_CampaignInfo)
    local C_QuestLine = Secret.QueryAPI(_G.C_QuestLine)
    local C_PerksActivities = Secret.QueryAPI(_G.C_PerksActivities)
    local GetAchievementInfo = Secret.WrapQuery(_G.GetAchievementInfo)
    local GetAchievementNumCriteria = Secret.WrapQuery(_G.GetAchievementNumCriteria, 0)
    local GetAchievementCriteriaInfo = Secret.WrapQuery(_G.GetAchievementCriteriaInfo)

    local previewTooltip
    local tooltipMembers = {}

    -- Created on first hover.
    local function GetPreviewTooltip()
        if not previewTooltip then
            previewTooltip = CreateFrame("GameTooltip", "LunaObjectiveTrackerPreviewTooltip", UIParent,
                "GameTooltipTemplate")
        end
        return previewTooltip
    end

    local function Hide()
        if previewTooltip then previewTooltip:Hide() end
    end

    local function Show(self)
        local tip = GetPreviewTooltip()
        if self.questID then
            tip:SetOwner(self, "ANCHOR_TOPRIGHT", 5, 0)
            -- Never use tip:SetHyperlink here. Quest and
            -- achievement hyperlinks may build shared UI-widget frames
            -- while execution is tainted by this addon. Blizzard later
            -- reuses those frames for Area-POI tooltips, where secret
            -- FontString measurements then fail. Plain text does not
            -- acquire anything from the shared widget pool.
            local title = C_QuestLog.GetTitleForQuestID(self.questID)
            if not Secret.CanAccessValue(title) then title = nil end
            tip:SetText(title or QUEST_LOG or "Quest", 1, 0.82, 0)
            local objectives = C_QuestLog.GetQuestObjectives(self.questID)
            if objectives then
                for _, obj in ipairs(objectives) do
                    if obj.text and Secret.CanAccessValue(obj.text) and obj.text ~= "" then
                        if obj.finished then
                            tip:AddLine(obj.text, 0.5, 0.5, 0.5)
                        else
                            tip:AddLine(obj.text, 0.8, 0.8, 0.8)
                        end
                    end
                end
            end
            if IsInGroup() then
                wipe(tooltipMembers)
                local maxUnit = IsInRaid() and 40 or 4
                local prefix = IsInRaid() and "raid" or "party"
                for i = 1, maxUnit do
                    local unit = prefix .. i
                    if UnitExists(unit) and not UnitIsUnit(unit, "player") then
                        if C_QuestLog.IsUnitOnQuest(unit, self.questID) then
                            local name = Secret.SafeUnitName(unit)
                            if name then
                                local _, classEn = Secret.SafeUnitClass(unit)
                                local color = classEn and RAID_CLASS_COLORS[classEn]
                                local r, g, b = 1, 1, 1
                                if color then r, g, b = color.r, color.g, color.b end
                                table.insert(tooltipMembers, { name = name, r = r, g = g, b = b })
                            end
                        end
                    end
                end
                if #tooltipMembers > 0 then
                    tip:AddLine(" ")
                    tip:AddLine("Party Members on Quest:")
                    for _, m in ipairs(tooltipMembers) do
                        tip:AddLine(m.name, m.r, m.g, m.b)
                    end
                end
            end
            local showedChain = false
            if C_CampaignInfo and C_CampaignInfo.GetCampaignID then
                local campaignID = C_CampaignInfo.GetCampaignID(self.questID)
                if campaignID and campaignID > 0 then
                    local info = C_CampaignInfo.GetCampaignInfo and
                        C_CampaignInfo.GetCampaignInfo(campaignID)
                    local chapterIDs = info and info.chapterIDs
                    if chapterIDs and #chapterIDs > 0 then
                        local currentChapterID = C_CampaignInfo.GetCurrentChapterID and
                            C_CampaignInfo.GetCurrentChapterID(campaignID)
                        tip:AddLine(" ")
                        tip:AddLine(((info and info.name) or "Campaign") .. " Chapters:")
                        for _, cid in ipairs(chapterIDs) do
                            local chapter = C_CampaignInfo.GetCampaignChapterInfo and
                                C_CampaignInfo.GetCampaignChapterInfo(cid)
                            if chapter and chapter.name then
                                local r, g, b
                                if chapter.isComplete then
                                    r, g, b = 0, 1, 0
                                elseif cid == currentChapterID then
                                    r, g, b = 1, 1, 0
                                else
                                    r, g, b = 1, 0.2, 0.2
                                end
                                tip:AddLine("  " .. chapter.name, r, g, b)
                            end
                        end
                        showedChain = true
                    end
                end
            end
            if not showedChain and C_QuestLine and C_QuestLine.GetQuestLineInfo and C_QuestLine.GetQuestLineQuests then
                local quMap = GetQuestUiMapID and GetQuestUiMapID(self.questID) or 0
                local plMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or 0
                local mapID = (quMap and quMap > 0) and quMap or plMap
                local lineInfo = mapID > 0 and C_QuestLine.GetQuestLineInfo(self.questID, mapID) or nil
                if not lineInfo and plMap > 0 and plMap ~= mapID then
                    lineInfo = C_QuestLine.GetQuestLineInfo(self.questID, plMap)
                end
                local lineQuests = lineInfo and lineInfo.questLineID and
                    C_QuestLine.GetQuestLineQuests(lineInfo.questLineID)
                if lineQuests and #lineQuests > 0 then
                    local currentIdx
                    for i, qID in ipairs(lineQuests) do
                        if qID == self.questID then
                            currentIdx = i; break
                        end
                    end
                    tip:AddLine(" ")
                    tip:AddLine((lineInfo.questLineName or "Quest Line") .. ":")
                    for i, qID in ipairs(lineQuests) do
                        local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qID)
                        if (not title or title == "") and C_QuestLog.RequestLoadQuestByID then
                            C_QuestLog.RequestLoadQuestByID(qID)
                            title = "Quest " .. qID
                        end
                        local isFlaggedDone = C_QuestLog.IsQuestFlaggedCompleted and
                            C_QuestLog.IsQuestFlaggedCompleted(qID)
                        local isOn = C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(qID)
                        local r, g, b
                        if qID == self.questID or isOn then
                            r, g, b = 1, 1, 0
                        elseif isFlaggedDone or (currentIdx and i < currentIdx) then
                            r, g, b = 0, 1, 0
                        else
                            r, g, b = 1, 0.2, 0.2
                        end
                        tip:AddLine("  " .. title, r, g, b)
                    end
                end
            end
            tip:Show()
        elseif self.achieID then
            tip:SetOwner(self, "ANCHOR_TOPRIGHT", 5, 0)
            local _, name, _, _, _, _, _, description = GetAchievementInfo(self.achieID)
            if not Secret.CanAccessValue(name) then name = nil end
            if not Secret.CanAccessValue(description) then description = nil end
            tip:SetText(name or ACHIEVEMENTS or "Achievement", 1, 0.82, 0)
            if description and description ~= "" then
                tip:AddLine(description, 0.8, 0.8, 0.8, true)
            end
            local numCriteria = GetAchievementNumCriteria(self.achieID) or 0
            for i = 1, numCriteria do
                local criteria, _, criterionDone = GetAchievementCriteriaInfo(self.achieID, i)
                if criteria and Secret.CanAccessValue(criteria) and criteria ~= "" then
                    if criterionDone then
                        tip:AddLine(criteria, 0.5, 1, 0.5)
                    else
                        tip:AddLine(criteria, 0.8, 0.8, 0.8)
                    end
                end
            end
            tip:Show()
        elseif self.perksActivityID then
            tip:SetOwner(self, "ANCHOR_TOPRIGHT", 5, 0)
            local allActivities = C_PerksActivities.GetPerksActivitiesInfo()
            if allActivities and allActivities.activities then
                for _, activity in ipairs(allActivities.activities) do
                    if activity.ID == self.perksActivityID then
                        tip:AddLine(activity.activityName, 1, 1, 1)
                        if activity.description and activity.description ~= "" then
                            tip:AddLine(activity.description, nil, nil, nil, true)
                        end
                        if activity.requirementsList and #activity.requirementsList > 0 then
                            tip:AddLine(" ")
                            for _, req in ipairs(activity.requirementsList) do
                                if req.requirementText then
                                    local r, g, b = 1, 1, 1
                                    if req.completed then r, g, b = 0, 1, 0 end
                                    tip:AddLine(req.requirementText, r, g, b)
                                end
                            end
                        end
                        break
                    end
                end
            end
            tip:Show()
        end
    end

    return { Show = Show, Hide = Hide }
end
