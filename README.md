# lazarus_bis
Gotta collect em all

## Credits
Initial anguish and DSK standalone scripts provided by Dlilah and ... from Verticordious.  
Other lists provided by myself, Dlilah and ...  

## Installation

You can install the script by doing either:  
a. Clone the repository to your MacroQuest lua folder, or  
b. Download the ZIP file and unzip it to your MacroQuest lua folder  

Once installed, you should have:  
```
macroquest/
  lua/
    lazbis/
      init.lua
      bis.lua
```

The first time the script is run, it will prompt to install the lsqlite3 LuaRock dependency from the MacroQuest LuaRocks server. This is needed to support the offline data.  

## Usage

Run the script with `/lua run lazbis`.  

You can add a startup command to `ingame.cfg` to have the script update the database whenever a character logs in to keep offline data mostly accurate.  
In your `mq/config/ingame.cfg` (create one if it doesn't exist) add:  
```
/docommand /timed ${Math.Random[10,100]} /lua run lazbis dumpinv
```
The `/timed ${Math.Random[10,100]}` is just to help avoid database conflicts from multiple toons logging in. The script should retry as well anyways.  

## Hailstone

The script also runs on the [Hailstone client](https://github.com/projecthailstone/hailstone-client), as an add-on or copied to `scripts/lua/lazbis`. What is different there:

- **Every character to be shown live has to run the script.** Without E3 (in HSMono) or MQ2DanNet it cannot be started on the others, so run `/lua run lazbis 0` on them, for example from `InGame.cfg`. It waits in the background without a window. `/lua run lazbis 0 dumpinv` also updates the offline data first.
- On a character which runs in the background, `/bis` opens the window. Closing it goes back to the background.
- With E3 or MQ2DanNet the others are started as on MacroQuest, and end with the window.
- Only Hailstone clients on the same PC see each other, never MacroQuest clients.
- The database is `scripts/config/lazbis/lazbis.db`. To keep your offline data, stop MacroQuest and copy `lazbis.db` from its `resources` folder to it (with `lazbis.db-wal`, if that is there and not empty).
- There is no MQ2LinkDB. Clicking an item opens its window instead of linking it, by the id from your bags, your bank or `itemids.lua`. Items whose id is not known only give a message.
- Choosing `Group` in the character list only filters who is shown.

To build the add-on, run `python tools/make_hailstone_addon.py --client <hailstone-client> --out <release folder>`. The differences are in `bisclient.lua`. After changing `bis.lua`, write `itemids.lua` again with `tools/make_itemids.py`. `tests/multiclient.lua` tests several characters outside the game.

## Overview
Lazarus BIS provides a live item tracker for all of your logged in characters.  
It also writes the data to a local sqlite3 db to support showing offline characters as well.  

### Features

- Track who has what items across all currently logged in characters for Anguish, Dreadspire, FUKU, HC Zones, Hand aug, Pre-Anguish, Quest items, Sebilis, Veksar and Vendor items.  
- Track who has what items across offline characters who have run the script at some point in time.  
- Shows who needs an item if the item is linked in chat.  
- Announce who needs an item into chat when an item is linked in chat.  
- Filter what rows are displayed using the search bar. You can search by any item name text in the table such as "infused flux".  
- Show what slots each character has items in. Uncheck the box "Show slots" to hide slot information.  
- Only show items which characters are missing. Check the box "Show Missing Only" to filter out items you already have.  
- Show all characters or only grouped characters. In case you have extra characters logged in like buffers which you don't want to track, you can show only grouped characters from the dropdown menu.  
- Tooltips when hovering over items if the item is showing green because of some other item. For example, if you have crushed an anguish item but you have the Hex aug with that items focus, the item still shows as green.  
- Full stat food, quest and recipe info for new stat food quest on Project Lazarus.  

### How it works

When you start the script on a character, it will automatically broadcast to the rest of your characters to launch the script in the background.  
It will use `/e3bca` by default as long as you have the `mq2mono` plugin (E3Next users). Otherwise it will use `/dge` from MQ2DanNet.  
Once the script has started, it relies on the new-ish built-in communication feature in MQ to send all your characters item info back to the character which launched the script.
Characters will send updated info when the script starts, whenever you click the `refresh` button or when you switch what list you are viewing.

The character which initially started the script will persist all information which it receives from your bots into a local database for querying offline characters later.  

![](./images/need.png)  
![](./images/sebilis.png)  
![](./images/veksar.png)  
![](./images/dsk.png)  