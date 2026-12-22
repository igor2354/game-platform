extends RefCounted

const WIDTH := 4
var cells := {}
var vertical := {}

func span(key:String) -> int:
 match key.get_slice("#",0).get_slice(":",0):
  "svt","stg44": return 3
  "mp40","kit": return 2
 return 1

func area(key:String,pos:int,turned:bool,limit:int) -> Array:
 var n := span(key)
 if pos<0 or (not turned and pos%WIDTH+n>WIDTH): return []
 var result := []
 for i in n:
  var cell := pos+i*(WIDTH if turned else 1)
  if cell>=limit: return []
  result.append(cell)
 return result

func occupied(skip:=[]) -> Dictionary:
 var result := {}
 for key in cells:
  if key in skip: continue
  for i in area(key,int(cells[key]),vertical.get(key,false),100000): result[i] = key
 return result

func free_at(key:String,pos:int,turned:bool,limit:int,busy:Dictionary) -> bool:
 var indices := area(key,pos,turned,limit)
 if indices.is_empty(): return false
 for i in indices:
  if busy.has(i): return false
 return true

func fit(key:String,limit:int,preferred:=-1) -> bool:
 var busy := occupied([key])
 for turn in [vertical.get(key,false),not vertical.get(key,false)]:
  if preferred>=0 and free_at(key,preferred,turn,limit,busy):
   cells[key] = preferred
   vertical[key] = turn
   return true
  if preferred>=0: continue
  for pos in limit:
   if free_at(key,pos,turn,limit,busy):
    cells[key] = pos
    vertical[key] = turn
    return true
 return false

func move(key:String,pos:int,turned:bool,limit:int) -> bool:
 if not cells.has(key): return false
 var busy := occupied([key])
 var target := area(key,pos,turned,limit)
 if target.is_empty(): return false
 var swap := ""
 for i in target:
  if not busy.has(i): continue
  if swap!="" and swap!=busy[i]: return false
  swap = busy[i]
 if swap!="":
  busy = occupied([key,swap])
  for i in target: busy[i]=key
  if not free_at(swap,int(cells[key]),vertical.get(swap,false),limit,busy): return false
  cells[swap] = cells[key]
 cells[key] = pos
 vertical[key] = turned
 return true

func sync(keys:Array,limit:int,sort_items:=false) -> void:
 var old := cells.duplicate()
 cells.clear()
 if sort_items:
  vertical.clear()
  keys.sort_custom(func(a,b): return span(a)>span(b) if span(a)!=span(b) else a<b)
 else:
  for key in keys:
   if old.has(key): fit(key,int(limit),int(old[key]))
 for key in keys:
  if not cells.has(key) and not fit(key,limit):
   if not sort_items:
    sync(keys,limit,true)
    return
   fit(key,limit+keys.size()*4+4)
 for key in vertical.keys():
  if not cells.has(key): vertical.erase(key)
