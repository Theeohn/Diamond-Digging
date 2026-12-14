-- The fossil trader: the game's own shop screen, paying in spheres, not money.
return function(U)
  local E={}
  local Shop=require('src.ui.game3.shop_menu')
  local Items=require('src.core.game3.items_data')
  local Bag=require('src.core.game3.bag')
  local Text=require('src.core.game3.rom_text')
  local stock={'HELIX_FOSSIL','DOME_FOSSIL','OLD_AMBER'}
  -- by name now; by number once the game's item table is loaded (it may
  -- not be yet while mods load)
  local fossils={};for _,id in ipairs(stock)do fossils[id]=true end
  local numbered=false
  local function isFossil(id)
    if not numbered then
      local ok=pcall(function()for _,f in ipairs(stock)do local n=Items.toNumericId(f);if n then fossils[n]=true end end end)
      numbered=ok
    end
    return fossils[id]==true
  end
  function E:isOpen()return self.active and Shop.isOpen() and Shop._session==self.proxy end
  local info=Items.info
  Items.info=function(id)
    local original=info(id)
    if E.active and original and isFossil(id) then
      local copy={};for k,v in pairs(original)do copy[k]=v end;copy.price=25;return copy
    end
    return original
  end
  local description=Items.description
  Items.description=function(id)
    if E:isOpen() and isFossil(id)then return 'Trade 25 spheres per fossil.\nSmallest spheres go first.'end
    return description(id)
  end
  local plain,box=Text.plain,Text.box
  Text.plain=function(id,opts)
    if E:isOpen()then
      if id=='gText_TrainerCardMoney' then return 'SPHERES' end
      if id=='gText_PokedollarVar1' then return tostring(opts.stringVars[1])end
    end
    return plain(id,opts)
  end
  Text.box=function(id,opts)
    if E:isOpen()then
      if id=='gText_YouDontHaveMoney' then return 'You need more spheres.'end
      if id=='gText_Var1AndYouWantedVar2' then return 'Trade '..(Shop.qty*25)..' sphere(s)\nfor '..Shop.qty..' fossil(s)?'end
    end
    return box(id,opts)
  end
  function E:open(game)
    local s=game.session;U:state(s);s.bag=s.bag or Bag.new()
    self.session=s
    -- Only the bag is shared; shop writes to money cannot reach real money.
    self.proxy=setmetatable({money=#U.s.spheres,bag=s.bag,meta=s.meta},{__index=s})
    self.active=true
    Shop.show({session=self.proxy,items=stock,diamondFossilExchange=true,onClose=function()self.active=false;self.proxy=nil end})
    Shop.mode='buy';Shop._status=nil
  end
  function E:close()if self:isOpen()then Shop.close()end;self.active=false end
  -- The engine drives the shop; every key it reads, we settle the price in
  -- Spheres (the native shop charges only after Bag.canAdd and Bag.add both
  -- succeed, so a full Bag costs nothing).
  local handle=Shop.handleInput
  Shop.handleInput=function(input,...)
    if not E:isOpen() then return handle(input,...) end
    E.proxy.money=#U.s.spheres;E.proxy.bag=E.session.bag
    local before=E.proxy.money
    local result=handle(input,...)
    local spent=before-(E.proxy and E.proxy.money or before)
    for _=1,spent do
      local smallest=1
      for i,p in ipairs(U.s.spheres)do if p.size<U.s.spheres[smallest].size then smallest=i end end
      table.remove(U.s.spheres,smallest)
    end
    return result
  end
  return E
end
