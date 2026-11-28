package funkin.menus;

#if web
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.text.FlxText;
import funkin.backend.assets.Paths;
import funkin.backend.assets.WebLoader;

/**
	Shown while the next state's assets are fetched. A browser has to be given the
	chance to wait, so the switch only happens once the bar is full.
**/
@:dox(hide)
class WebLoadingState extends FlxState
{
	var prefixes:Array<String>;
	var next:Void->FlxState;
	var bar:FlxSprite;
	var label:FlxText;
	var diag:FlxText;
	public static var cneDiag:String = "";
	var total:Int = 1;
	var found:Int = -1;
	var loaded:Int = 0;
	var started:Bool = false;
	var settled:Bool = false;

	public function new(prefixes:Array<String>, next:Void->FlxState)
	{
		super();
		this.prefixes = prefixes;
		this.next = next;
	}

	override function create()
	{
		super.create();

		var bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF101010);
		add(bg);

		// the bar is drawn at its final size and scaled from 0 to 1; scaling a
		// one pixel sprite would only ever show one pixel of it
		var trackWidth = Std.int(FlxG.width * 0.8);
		var track = new FlxSprite().makeGraphic(trackWidth, 14, 0xFF2A2A2A);
		track.x = (FlxG.width - track.width) * 0.5;
		track.y = FlxG.height * 0.5;
		add(track);

		bar = new FlxSprite().makeGraphic(trackWidth, 14, 0xFF3CE03C);
		bar.x = track.x;
		bar.y = track.y;
		bar.origin.set(0, 0);
		bar.scale.x = 0;
		add(bar);

		label = new FlxText(0, track.y - 34, Std.int(FlxG.width), "Loading...");
		var face = Paths.font("vcr.ttf");
		if (face != null)
			label.setFormat(face, 20, 0xFFFFFFFF, "center");
		else
			label.setFormat(null, 20, 0xFFFFFFFF, "center");
		add(label);

		diag = new FlxText(0, track.y + 30, Std.int(FlxG.width), "");
		diag.setFormat(null, 14, 0xFFFFC040, "center");
		add(diag);
	}

	/**
		Reports what the asset library actually holds, so an empty run points at the
		library rather than at the folder matching.
	**/
	@:noCompletion private function __inspect():String
	{
		try
		{
			var lib = Paths.assetsTree;
			if (lib == null) return "tree=null";
			var n = 0;
			@:privateAccess
			for (k in lib.types.keys()) n++;
			var inner = 0;
			for (l in lib.libraries)
			{
				@:privateAccess
				for (k in l.types.keys()) inner++;
			}
			return "tree=" + n + " inner=" + inner;
		}
		catch (e:Dynamic) return "inspect failed: " + Std.string(e);
	}

	/**
		Reads one sound and one image back through the same API the game uses, so the
		loading screen says whether the freshly cached assets are actually reachable.
	**/
	@:noCompletion private function __checkAssets():String
	{
		try
		{
			var list:Dynamic = Reflect.field(js.Browser.window, "__CNE_ASSETS");
			var arr:Array<Dynamic> = cast list;
			var soundId:String = null;
			var imageId:String = null;
			var iconId:String = null;
			for (e in arr)
			{
				var id:String = Reflect.field(e, "id");
				var kind:String = Reflect.field(e, "t");
				if (id == null || id.indexOf("assets%2F") != 0) continue;
				var plain = StringTools.urlDecode(id);
				if (kind == "SOUND" && soundId == null) soundId = plain;
				if (kind == "IMAGE")
				{
					if (imageId == null) imageId = plain;
					if (iconId == null && plain.indexOf("assets/images/icons/") == 0) iconId = plain;
				}
			}
			var checkId = iconId != null ? iconId : imageId;
			var out = "";
			if (soundId != null)
				out += "snd=" + (openfl.utils.Assets.getSound(soundId) != null) + " ";
			if (checkId != null)
				out += "img=" + (openfl.utils.Assets.getBitmapData(checkId) != null);
			return out;
		}
		catch (e:Dynamic) return "check failed"; 
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (!started)
		{
			started = true;
			cneDiag = __inspect();
			if (diag != null) diag.text = cneDiag;
			WebLoader.preload(prefixes, function(l:Int, t:Int) {
				loaded = l;
				total = t <= 0 ? 1 : t;
				found = t;
			}, function() {
				// the screen is held for a moment either way: a run that matched nothing
				// used to flicker past before the counts could be read
				settled = true;
				label.text = "matched " + found + "   loaded " + loaded;
				var check = __checkAssets();
				if (diag != null)
					diag.text = cneDiag + "   " + check + "\nok=" + WebLoader.lastOk + " fail=" + WebLoader.lastFailed
						+ " fImg=" + WebLoader.lastFailImage + " fSnd=" + WebLoader.lastFailSound
						+ " fTxt=" + WebLoader.lastFailText + " err=" + WebLoader.lastFailedMsg + " first=" + WebLoader.lastFailedId;
				haxe.Timer.delay(function() FlxG.switchState(next()), 6000);
			});
		}

		if (settled) return;

		var p = loaded / total;
		if (p > 1) p = 1;
		bar.scale.x = p;
		label.text = "Loading " + loaded + " / " + found + "   " + Std.int(p * 100) + "%";
	}
}
#end
