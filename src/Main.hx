package mods.popup_hider;

import events.ChatLogEvent;
import mods.api.Context;
import mods.api.Mod;
import mods.api.settings.Flag;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.InteractiveObject;
import openfl.events.DataEvent;
import openfl.events.Event;

/**
 * Hides the game's pop-ups: the floor start banner (START!, or the ULTIMATE RAMPAGE logo in Ultimate
 * Rampage), Victory and Defeat, the next floor countdown, the Ultimate Rampage floor bonus (with the
 * dark curtain behind it), Kill Switch, the king on the revive panel, the friend online/offline and
 * joined/left notices, and the LEVEL UP! pop-up of the results screen. Display only: each is made
 * transparent and click-through while the game plays it as usual, so no timing, reward or server exchange
 * changes. The level-up pop-up is never opened instead: its only cause, the results screen's "time to
 * share" event, is kept from the game's level-up controller, its only listener.
 *
 * Social Toast Management's toasts follow the two notice options through that mod's own contract: its
 * "hide" event on the game's event manager, sent again when it says it is ready. (Setting a public static
 * of another mod with Type.resolveClass + Reflect.setField does not reach it on DRH 21.)
 *
 * They are found as the game adds them to its scene layers (public `sceneGraphManager.getLayer`), by
 * their instance names. Only what is added to a layer or to its holder is looked at: the clips' own
 * animations, which add children all the time deeper down, are skipped at once. A notice is told apart
 * by the chat log line the game writes for it right after adding it. Reading the game's scene is why
 * the mod is `extends`.
 */
class Main extends Mod {
	/** Scene layers: dungeon screens (banners) and pop-ups. */
	static inline var SCREENS_LAYER = 50;

	static inline var POPUP_LAYER = 105;

	/** The game's pop-up curtain (a black sheet at half alpha) has this layer to itself. */
	static inline var CURTAIN_LAYER = 104;

	/** Banner clips of the game's dungeon screens, by instance name, and the option hiding each. */
	static final BANNERS:Map<String, String> = [
		"scrn_start_instance" => "start",
		"scrn_floor" => "start",
		"scrn_victory_instance" => "victory",
		"scrn_defeat" => "victory",
		// The next floor countdown, started when a player goes through the exit of a regular floor.
		"scrn_countdown_instance" => "next",
		"scrn_killSwitchEngage" => "kill"
	];

	/** The option ids, in the order of the MODS page. */
	static final IDS = ["start", "victory", "next", "levelup", "bonus", "kill", "king", "friends", "joins"];

	/** The results screen sends it; the game's level-up controller then opens its pop-up, if any. */
	static inline var SHARE_LEVEL_UP = "TIME_TO_SHARE_LEVEL_UP_EVENT";

	/** Social Toast Management's contract: the toasts not to show, and its word that it started. */
	static inline var TOASTS_HIDE = "social_toast_management:hide";

	static inline var TOASTS_READY = "social_toast_management:ready";

	/** The chat log types the game writes for its notices, and the option hiding each. */
	static final NOTICES:Map<String, String> = [
		"FRIEND_STATUS_ONLINE" => "friends",
		"FRIEND_STATUS_OFFLINE" => "friends",
		"JOINED_DUNGEON" => "joins",
		"LEFT_DUNGEON" => "joins"
	];

	var ctx:Context;

	var all:Flag;

	var options:Map<String, Flag> = new Map();

	/** "Hide all" and the single options are being set to match each other, not by the player. */
	var syncing:Bool = false;

	var screens:Null<DisplayObject>;

	/** What is hidden or shown, kept while on screen so a change of option applies at once. */
	var found:Array<{clip:DisplayObject, option:String}> = [];

	/** The game said an Ultimate Rampage floor is complete: its bonus pop-up is the next one added. */
	var bonusNext:Bool = false;

	/** The curtain's layer, hidden while a hidden bonus pop-up is on screen and no other pop-up is. */
	var curtain:Null<DisplayObject>;

	var curtainHidden:Bool = false;

	/** A notice just added to the screens' layer: its chat log line, written next, says which it is. */
	var notice:Null<DisplayObject>;

	var onChatLogListener:Event->Void;

	var onShareListener:Event->Void;

	var onToastsReadyListener:Event->Void;

	/** What Social Toast Management was last told, so it is told only of a change. */
	var toldToasts:Null<String>;

	override public function init(ctx:Context):Void {
		this.ctx = ctx;
		all = ctx.settings.flag("all", "Hide all pop-ups", "Ticks or unticks every pop-up below.", false);
		add("start", "Floor start", "START! (UR logo in UR) and FLOOR 1 OF 2.");
		add("victory", "Victory/Defeat", "The VICTORY! and DEFEAT banners.");
		add("next", "Next floor", "Next floor countdown when a player exits.");
		add("levelup", "Level up", "The LEVEL UP! pop-up on the results screen.");
		add("bonus", "UR floor bonus", "Rewards after each UR floor.");
		add("kill", "Kill switch", "KILL SWITCH ENGAGED.");
		add("king", "King on death", "The king's taunt on the revive panel.");
		add("friends", "Friends on/off", "Online/offline toasts (still in chat).");
		add("joins", "Players join/left", "Joined/left dungeon toasts (still in chat).");
		if (all.value)
			setEach(true);
		all.onChange(function(on) {
			if (syncing)
				return;
			setEach(on);
			logOptions();
			apply();
		});
	}

	function add(id:String, label:String, description:String):Void {
		var option = ctx.settings.flag(id, label, description, false);
		option.onChange(function(_) {
			if (syncing)
				return;
			// "Hide all" is ticked exactly when every single option is.
			syncing = true;
			all.value = Lambda.foreach(options, o -> o.value);
			syncing = false;
			logOptions();
			apply();
		});
		options.set(id, option);
	}

	/** One line per change of the options, as the player set them. */
	function logOptions():Void {
		ctx.log("options: all " + all.value + ", " + [for (id in IDS) id + " " + options.get(id).value].join(", "));
	}

	function setEach(on:Bool):Void {
		syncing = true;
		for (option in options)
			option.value = on;
		syncing = false;
	}

	override public function ready(ctx:Context):Void {
		var game = ctx.core.facade;
		for (index in [SCREENS_LAYER, POPUP_LAYER]) {
			var layer = game.sceneGraphManager.getLayer(index);
			if (layer == null) {
				ctx.log("scene layer " + index + " not found: its pop-ups stay as they are");
				continue;
			}
			if (index == SCREENS_LAYER)
				screens = layer;
			layer.addEventListener(Event.ADDED, onAdded);
		}
		curtain = game.sceneGraphManager.getLayer(CURTAIN_LAYER);
		game.eventManager.addEventListener("II_FLOOR_COMPLETE", function(_) bonusNext = true);
		onChatLogListener = onChatLog;
		game.eventManager.addEventListener("CHAT_LOG_EVENT", onChatLogListener);
		// Before the game's own listener, which opens the pop-up.
		onShareListener = function(event:Event) {
			if (!options.get("levelup").value)
				return;
			event.stopImmediatePropagation();
			ctx.log("kept the level up pop-up closed");
		};
		game.eventManager.addEventListener(SHARE_LEVEL_UP, onShareListener, false, 1000);
		// Told again when it starts after this mod; nobody listens when it is not installed.
		onToastsReadyListener = function(_) {
			toldToasts = null;
			tellToasts();
		};
		game.eventManager.addEventListener(TOASTS_READY, onToastsReadyListener);
		tellToasts();
	}

	/** Social Toast Management's toasts follow the two notice options. */
	function tellToasts():Void {
		var kinds = [for (id in ["friends", "joins"]) if (options.get(id).value) id].join(",");
		if (kinds == toldToasts)
			return;
		toldToasts = kinds;
		var game = ctx.core.facade;
		if (game != null)
			game.eventManager.dispatchEvent(new DataEvent(TOASTS_HIDE, false, false, kinds));
	}

	override public function dispose():Void {
		var game = ctx.core.facade;
		if (game != null && onChatLogListener != null)
			game.eventManager.removeEventListener("CHAT_LOG_EVENT", onChatLogListener);
		if (game != null && onShareListener != null)
			game.eventManager.removeEventListener(SHARE_LEVEL_UP, onShareListener);
		if (game != null && onToastsReadyListener != null)
			game.eventManager.removeEventListener(TOASTS_READY, onToastsReadyListener);
		// Its toasts are back to its own options.
		if (game != null && toldToasts != null && toldToasts != "")
			game.eventManager.dispatchEvent(new DataEvent(TOASTS_HIDE, false, false, ""));
		toldToasts = null;
		dim(false);
		found = [];
		notice = null;
	}

	/** The game logs each notice in the chat right after adding it: that line tells which one it is. */
	function onChatLog(event:Event):Void {
		var log = Std.downcast(event, ChatLogEvent);
		var added = notice;
		notice = null;
		if (log == null || added == null || added.stage == null || !NOTICES.exists(log.chatLogType))
			return;
		keep(added, NOTICES.get(log.chatLogType));
	}

	/** The game's notice box (friend status, joins, bonuses): a label and an icon. */
	static function isNotice(node:DisplayObject):Bool {
		var box = Std.downcast(node, DisplayObjectContainer);
		return box != null && box.getChildByName("label") != null && box.getChildByName("icon") != null;
	}

	function onAdded(event:Event):Void {
		var added:DisplayObject = cast event.target;
		var layer:DisplayObject = cast event.currentTarget;
		var parent = added.parent;
		// Only what is added to the layer or to its holder; anything deeper is a clip animating.
		if (parent != layer && (parent == null || parent.parent != layer))
			return;
		if (layer == screens) {
			if (parent == layer && isNotice(added))
				notice = added;
			else
				findBanners(added, 2);
		} else if (parent == layer) {
			// The revive panel: its king (with his speech balloon) is a child of its own.
			var panel = Std.downcast(added, DisplayObjectContainer);
			var king = panel == null ? null : panel.getChildByName("revive_king");
			if (king != null) {
				keep(king, "king");
				dim(false);
			} else if (bonusNext) {
				bonusNext = false;
				keep(added, "bonus");
				added.addEventListener(Event.REMOVED_FROM_STAGE, bonusGone);
			} else {
				// Another pop-up needs the curtain.
				dim(false);
			}
		}
	}

	function bonusGone(event:Event):Void {
		(cast event.currentTarget : DisplayObject).removeEventListener(Event.REMOVED_FROM_STAGE, bonusGone);
		dim(false);
	}

	/** Hides the curtain's layer, or gives it back. Hidden, it neither darkens nor takes clicks. */
	function dim(hide:Bool):Void {
		if (curtain == null || hide == curtainHidden)
			return;
		curtainHidden = hide;
		curtain.visible = !hide;
		ctx.log(hide ? "hid the pop-up curtain" : "gave the pop-up curtain back");
	}

	/** The banners are children of the screens' root, itself inside a holder: at most two levels down. */
	function findBanners(node:DisplayObject, depth:Int):Void {
		if (BANNERS.exists(node.name)) {
			keep(node, BANNERS.get(node.name));
			return;
		}
		if (depth == 0 || !Std.isOfType(node, DisplayObjectContainer))
			return;
		var container:DisplayObjectContainer = cast node;
		for (i in 0...container.numChildren)
			findBanners(container.getChildAt(i), depth - 1);
	}

	/** Hides or shows `clip`, kept while on screen only: what the game took away is let go here too. */
	function keep(clip:DisplayObject, option:String):Void {
		found = [for (entry in found) if (entry.clip.stage != null && entry.clip != clip) entry];
		found.push({clip: clip, option: option});
		show(clip, option);
	}

	/** Applies the options to what is on screen, and forgets what the game took away. */
	function apply():Void {
		tellToasts();
		found = [for (entry in found) if (entry.clip.stage != null) entry];
		for (entry in found)
			show(entry.clip, entry.option);
	}

	function show(clip:DisplayObject, option:String):Void {
		var hide = options.get(option).value;
		if (option == "bonus")
			dim(hide && clip.stage != null);
		var alpha = hide ? 0.0 : 1.0;
		if (clip.alpha == alpha)
			return;
		clip.alpha = alpha;
		if (Std.isOfType(clip, InteractiveObject))
			(cast clip : InteractiveObject).mouseEnabled = !hide;
		if (Std.isOfType(clip, DisplayObjectContainer))
			(cast clip : DisplayObjectContainer).mouseChildren = !hide;
		ctx.log((hide ? "hid " : "shows ") + option + " (" + clip.name + ")");
	}
}
