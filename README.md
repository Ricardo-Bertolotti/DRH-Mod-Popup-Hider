# Popup Hider

A mod for [Dungeon Rampage Haxe](https://github.com/Tutez64/Dungeon-Rampage-Haxe), made from [DRH-Mods-Template](https://github.com/Tutez64/DRH-Mods-Template).

<!-- drh:show -->
Hides the pop-ups that cover the screen at the start and end of floors, so you keep sight of the action, plus the king on the revive panel and the friend and player toasts that slide in (the game's own, and Social Toast Management's if you have it).

Options in the game's **MODS** tab, all off by default (nothing is hidden until you tick it):

- **Hide all pop-ups**: ticks or unticks every pop-up below at once. It stays ticked only while all of them are.
- **Floor start**: the START! and FLOOR 1 OF 2 banner; in Ultimate Rampage, the ULTIMATE RAMPAGE logo with its chains.
- **Victory/Defeat**: the VICTORY! and DEFEAT banners.
- **Next floor**: the next floor countdown shown when a player goes through the exit of a regular floor.
- **Level up**: the LEVEL UP! pop-up with its SWEET button on the results screen (at levels 3, 4, 5, 10, 15, then every 10). It is never opened, so there is nothing to close.
- **UR floor bonus**: the rewards shown after each Ultimate Rampage floor, and the dark curtain behind them.
- **Kill switch**: KILL SWITCH ENGAGED (the kill switch icon by the timer stays).
- **King on death**: Lord Dinglepus and his taunt on the revive panel (the revive buttons stay).
- **Friends on/off**: the "is now online / offline" toasts (still written in the chat log).
- **Players join/left**: the "joined / left your dungeon" toasts (still written in the chat log).

Display only: the game plays everything as usual, just invisible and click-through, so timings, rewards and what is sent to the server do not change. The level-up pop-up only says congratulations, so leaving it closed changes nothing either. No key is bound.
<!-- /drh:show -->

## Changelog

### 1.3.0

- New option: Level up, the LEVEL UP! pop-up on the results screen.
- Social Toast Management's toasts now follow Friends on/off and Players join/left through that mod's own hide event (Social Toast Management 1.1.0 or later), not by looking for them on screen.
- Updated for DRH 21 and API 1.7.1.

### 1.2.0

- Victory is now Victory/Defeat: it hides the DEFEAT banner too.
- New option: Next floor, the countdown shown when a player goes through the exit of a regular floor.
- Friends on/off and Players join/left (new names) also hide Social Toast Management's toasts when it is installed.
- Updated for DRH 20 and API 1.7.

### 1.1.0

- New options: King on death, Friend online/offline, Player joined/left game.
- Kill switch now sits under UR floor bonus in the options.

### 1.0.1

- UR floor bonus also hides the dark curtain behind it, given back as soon as another pop-up opens.
- Pop-ups are let go as soon as they leave the screen, so nothing grows over a long session.

### 1.0.0

- First release: Floor start, Victory, Kill switch and UR floor bonus, plus Hide all.

## License

GPL-3.0, see [LICENSE](LICENSE).
