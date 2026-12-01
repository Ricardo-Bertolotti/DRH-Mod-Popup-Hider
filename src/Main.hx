package mods.popup_hider;

import mods.api.Context;
import mods.api.Mod;
import mods.api.settings.Flag;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.InteractiveObject;
import openfl.events.Event;

/**
 * Hides the game's dungeon pop-ups: the floor start banner (START!, or the ULTIMATE RAMPAGE logo in
 * Ultimate Rampage), Victory, Kill Switch and the Ultimate Rampage floor bonus (with the dark curtain
 * behind it). Display only: each is made transparent and click-through while the game plays it as
 * usual, so no timing, reward or server exchange changes.
 *
 * They are found as the game adds them to its scene layers (public `sceneGraphManager.getLayer`), by
 * their instance names. Only what is added to a layer or to its holder is looked at: the clips' own
 * animations, which add children all the time deeper down, are skipped at once. Reading the game's
 * scene is why the mod is `extends`.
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
		"scrn_killSwitchEngage" => "kill"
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

	override public function init(ctx:Context):Void {
		this.ctx = ctx;
		all = ctx.settings.flag("all", "Hide all pop-ups", "Ticks or unticks every pop-up below.", false);
		add("start", "Floor start", "START! (UR logo in UR) and FLOOR 1 OF 2.");
		add("victory", "Victory", "The VICTORY! banner.");
		add("kill", "Kill switch", "KILL SWITCH ENGAGED.");
		add("bonus", "UR floor bonus", "Rewards after each UR floor.");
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
		ctx.log("options: all " + all.value + ", " + [for (id in ["start", "victory", "kill", "bonus"]) id + " " + options.get(id).value].join(", "));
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
	}

	override public function dispose():Void {
		dim(false);
		found = [];
	}

	function onAdded(event:Event):Void {
		var added:DisplayObject = cast event.target;
		var layer:DisplayObject = cast event.currentTarget;
		var parent = added.parent;
		// Only what is added to the layer or to its holder; anything deeper is a clip animating.
		if (parent != layer && (parent == null || parent.parent != layer))
			return;
		if (layer == screens) {
			findBanners(added, 2);
		} else if (parent == layer) {
			if (bonusNext) {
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
