package mods.popup_hider;

import events.ChatLogEvent;
import mods.api.Context;
import mods.api.Mod;
import mods.api.settings.Flag;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.InteractiveObject;
import openfl.events.Event;
import openfl.text.TextField;

/**
 * Hides the game's pop-ups: the floor start banner (START!, or the ULTIMATE RAMPAGE logo in Ultimate
 * Rampage), Victory and Defeat, the next floor countdown, the Ultimate Rampage floor bonus (with the
 * dark curtain behind it), Kill Switch, the king on the revive panel, and the friend online/offline and
 * joined/left notices, the game's and Social Toast Management's. Display only: each is made transparent
 * and click-through while the game plays it as usual, so no timing, reward or server exchange changes.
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
	static final IDS = ["start", "victory", "next", "bonus", "kill", "king", "friends", "joins"];

	/** Social Toast Management's overlay layer, if that mod is installed: its toasts are hidden too. */
	static inline var TOASTS_LAYER = "mod:social_toast_management";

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

	var toasts:Null<DisplayObject>;

	override public function init(ctx:Context):Void {
		this.ctx = ctx;
		all = ctx.settings.flag("all", "Hide all pop-ups", "Ticks or unticks every pop-up below.", false);
		add("start", "Floor start", "START! (UR logo in UR) and FLOOR 1 OF 2.");
		add("victory", "Victory/Defeat", "The VICTORY! and DEFEAT banners.");
		add("next", "Next floor", "Next floor countdown when a player exits.");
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
		// Every mod's layer sits in one shared overlay, named "mod:" + its id.
		toasts = ctx.overlay.parent == null ? null : ctx.overlay.parent.getChildByName(TOASTS_LAYER);
		if (toasts != null) {
			toasts.addEventListener(Event.ADDED, onToastAdded);
			ctx.log("Social Toast Management found: its toasts follow the options too");
		}
	}

	override public function dispose():Void {
		var game = ctx.core.facade;
		if (game != null && onChatLogListener != null)
			game.eventManager.removeEventListener("CHAT_LOG_EVENT", onChatLogListener);
		if (toasts != null)
			toasts.removeEventListener(Event.ADDED, onToastAdded);
		toasts = null;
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

	/**
	 * A Social Toast Management toast, added to its stack (a child of its layer). Joined/left toasts carry
	 * a FRIEND or RANDOM tag; online/offline ones have none. Left alone while its toasts are being moved,
	 * so its sample stays in sight.
	 */
	function onToastAdded(event:Event):Void {
		var toast = Std.downcast(event.target, DisplayObjectContainer);
		var stack = toast == null ? null : Std.downcast(toast.parent, InteractiveObject);
		if (stack == null || stack.parent != toasts || stack.mouseEnabled)
			return;
		var option = "friends";
		for (i in 0...toast.numChildren) {
			var field = Std.downcast(toast.getChildAt(i), TextField);
			if (field != null && (field.text == "FRIEND" || field.text == "RANDOM"))
				option = "joins";
		}
		keep(toast, option);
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
