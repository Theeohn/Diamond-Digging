-- The Mining Tools key item: sold once at any PokeMart, used from the Bag
-- to save and enter the Underground.  Its id is MINING_TOOLS; saves from
-- 0.3.x and 0.4.0 hold it as DIAMOND_DIGGING, which Bag.migrate renames
-- when the save loads (and a registered SELECT item with it).
return function(U,Maps,A,warp)
  local T={ID='MINING_TOOLS',OLD='DIAMOND_DIGGING',NAME='Mining Tools'}
  local Items=require('src.core.game3.items_data')
  local Bag=require('src.core.game3.bag')

  -- the old id becomes the new one in every pocket, before the engine
  -- rebuilds the bag's stacks; one copy at most, as a key item
  local migrate=Bag.migrate
  function Bag.migrate(bag,...)
    if type(bag)=='table' and type(bag.pockets)=='table' then
      local seen=false
      for _,slots in pairs(bag.pockets)do
        if type(slots)=='table' then
          for i=#slots,1,-1 do
            local slot=slots[i]
            if type(slot)=='table' and (slot.id==T.OLD or slot.id==T.ID) then
              if seen then table.remove(slots,i) else seen=true; slot.id=T.ID; slot.qty=1 end
            end
          end
        end
      end
      if type(bag.stacks)=='table' then bag.stacks[T.OLD]=nil end
    end
    return migrate(bag,...)
  end
  -- A save keeps what the game can't store itself (a mod's key item) in its
  -- sidecar, and loading puts it back with Bag.add under the id it was saved
  -- with.  Anything that names the old id means the Mining Tools.
  local function newId(id)if id==T.OLD then return T.ID end return id end
  local bagAdd,bagHas,bagGet,bagRemove=Bag.add,Bag.has,Bag.get,Bag.remove
  function Bag.add(bag,id,qty,...)
    if id==T.OLD or id==T.ID then
      if bagHas(bag,T.ID,1) then return true end
      return bagAdd(bag,T.ID,1,...)
    end
    return bagAdd(bag,id,qty,...)
  end
  function Bag.has(bag,id,...)return bagHas(bag,newId(id),...)end
  function Bag.get(bag,id,...)return bagGet(bag,newId(id),...)end
  function Bag.remove(bag,id,...)return bagRemove(bag,newId(id),...)end

  -- on every new session: the SELECT shortcut moves to the new id, and a
  -- save that bought the Mining Tools but no longer has them (the old id
  -- was dropped by 0.4.1 on load, then saved that way) gets them back
  function T.migrateSession(session)
    if type(session)~='table' then return end
    if session.registeredItem==T.OLD then session.registeredItem=T.ID end
    local meta=session.meta
    if type(session.bag)=='table' and meta and meta.diamondDiggingPurchased
      and not bagHas(session.bag,T.ID,1) then
      pcall(bagAdd,session.bag,T.ID,1)
    end
  end
  local Shop=require('src.ui.game3.shop_menu')
  local BagChrome=require('src.ui.game3.bag_chrome')
  local iconImage=BagChrome.iconImage
  local kitIcon
  BagChrome.iconImage=function(id)
    if id~=T.ID then return iconImage(id)end
    if not kitIcon then
      kitIcon=assert(U.mod.assets:image('assets/miner_kit.png'))
      kitIcon:setFilter('linear','linear')
    end
    return kitIcon
  end
  local drawItemIcon=BagChrome.drawItemIcon
  BagChrome.drawItemIcon=function(id,x,y,scale)
    if id~=T.ID then return drawItemIcon(id,x,y,scale)end
    local im=BagChrome.iconImage(id);local w,h=im:getDimensions()
    local size=24*(scale or 1);local fit=size/math.max(w,h)
    love.graphics.setColor(1,1,1,1)
    love.graphics.draw(im,(x or 0)+(size-w*fit)/2,(y or 0)+(size-h*fit)/2,0,fit,fit)
    return true
  end
  local Runtime=require('src.core.game3.runtime')
  local ItemUse=require('src.core.game3.item_use')
  local Message=require('src.ui.game3.message')
  local Choice=require('src.ui.game3.choice')
  local Field=require('src.core.game3.field')
  local Warp=require('src.core.game3.warp')
  local Player=require('src.core.game3.player')
  local Ow=require('src.core.game3.ow_sprites')
  local Sections=require('src.import.gba.map_sections_extract')
  local info=Items.info
  Items.info=function(id)
    if id==T.ID then return {id=T.ID,name=T.NAME,pocket='KEY_ITEMS',fieldUse='mining_tools',price=500,
      description='A pick, a hammer and a\nlamp for the Underground.',importance=1,registrability=0,battleUsage=0}end
    return info(id)
  end
  local sectionInfo=Sections.getInfo
  Sections.getInfo=function(sec,id,floor)
    if id==U.MAP then return {id='MAPSEC_DIAMOND_UNDERGROUND',name='The Underground',rawName='The Underground',floorNum=0,resolved=true}end
    if id==U.BASE then return {id='MAPSEC_DIAMOND_UNDERGROUND',name='Secret Base',rawName='Secret Base',floorNum=0,resolved=true}end
    return sectionInfo(sec,id,floor)
  end
  local function owned(s)return s and ((s.meta and s.meta.diamondDiggingPurchased) or (s.bag and Bag.has(s.bag,T.ID,1)))end
  local canAdd=Bag.canAdd
  Bag.canAdd=function(bag,id,n)
    if id==T.ID and ((tonumber(n) or 1)~=1 or Bag.has(bag,id,1)) then return false end
    return canAdd(bag,id,n)
  end
  local show=Shop.show
  Shop.show=function(opts)
    if opts and opts.diamondFossilExchange then return show(opts)end
    opts=opts or {};local copy={};for k,v in pairs(opts)do copy[k]=v end
    local s=opts.session or Runtime.getSession();copy.items={}
    for _,id in ipairs(opts.items or {})do if id~=T.ID then copy.items[#copy.items+1]=id end end
    if s and not owned(s) then copy.items[#copy.items+1]=T.ID end
    return show(copy)
  end
  local handle=Shop.handleInput
  Shop.handleInput=function(input)
    local special=Shop._pending and Shop._pending.id==T.ID
    if special then Shop.qty=1 end
    local filtered=input
    if special and Shop.mode=='buy_qty' then
      filtered=setmetatable({wasPressed=function(_,key)
        if key=='up' or key=='down' or key=='left' or key=='right' then return false end
        return input:wasPressed(key)
      end},{__index=input})
    end
    local result=handle(filtered)
    local s=Shop._session
    if s and s.bag and Bag.has(s.bag,T.ID,1) then
      s.meta=s.meta or {};s.meta.diamondDiggingPurchased=true
      local changed=false;local rows={}
      for _,id in ipairs(Shop._items or {})do if id==T.ID then changed=true else rows[#rows+1]=id end end
      if changed then Shop._items=rows;Shop._rowsGen=(Shop._rowsGen or 0)+1;Shop.cursor=math.min(Shop.cursor or 1,#rows+1)end
    end
    return result
  end
  local function underground(s)return s and (s.map==U.MAP or s.map==U.BASE)end
  -- nil when the Underground can open, else the reason it can't
  function T.blocked(game)
    if A.state~='ready' then A.check() end
    if A.state~='ready' then return A.reason() end
    local ok,err=Maps.build(game)
    if not ok then return err end
  end
  function T.prompt(game)
    local s=game and game.session
    if not s or underground(s) or Warp.isBusy()then return end
    Field.lock()
    local why=T.blocked(game)
    if why then Message.show(why,function()Field.unlock()end);return end
    Message.showStay('Are you ready to go down to the Underground?',{speed=0})
    Choice.yesNo(function(yes)
      Message.close()
      if not yes then Field.unlock();return end
      local state=U:state(s)
      local old=state.returnLocation
      state.returnLocation={map=s.map,x=Player.cellX or s.x,y=Player.cellY or s.y,facing=Player.facing or s.facing or 'down'}
      state.playerGraphicsId=Ow.playerGraphicsId(game)
      local ok,saved=pcall(game.saveGame,game)
      if not ok or saved~=true then
        state.returnLocation=old
        Message.show('The game could not be saved. You have not gone down.',function()Field.unlock()end)
        return
      end
      Field.unlock()
      -- back where you last stood down there, on open floor
      local x,y=state.x,state.y
      if not U:open(x,y) then x,y=U:nearest(x,y) end
      state.inBase=false
      warp(U.MAP,x,y,state.facing or 'down')
    end,{left=20,top=6})
  end
  -- used down here: the Mining Tools
  T.kit=nil
  local use=ItemUse.useField
  ItemUse.useField=function(session,bag,id,...)
    if id~=T.ID then return use(session,bag,id,...)end
    local game=Runtime._game
    if not game or not Bag.has(bag,T.ID,1)then return false,'none','You do not have the Mining Tools.'end
    if Warp.isBusy()then return false,'none','The Mining Tools cannot be used right now.'end
    if underground(session) then
      if T.kit then
        if ItemUse.setUpOnFieldCallback(T.kit) then return true,'escape' end
        T.kit();return true,'mining_tools'
      end
      return false,'none','Open the Mining Tools from the START menu.'
    end
    local cb=function()T.prompt(game)end
    if ItemUse.setUpOnFieldCallback(cb) then return true,'escape' end
    cb();return true,'mining_tools'
  end
  return T
end

