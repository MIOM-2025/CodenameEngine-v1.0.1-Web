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

		var track = new FlxSprite().makeGraphic(1, 1, 0xFF2A2A2A);
		track.setGraphicSize(Std.int(FlxG.width * 0.8), 14);
		track.updateHitbox();
		track.x = (FlxG.width - track.width) * 0.5;
		track.y = FlxG.height * 0.5;
		add(track);

		bar = new FlxSprite().makeGraphic(1, 1, 0xFF3CE03C);
		bar.setGraphicSize(Std.int(track.width), 14);
		bar.updateHitbox();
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
			var lib = lime.utils.Assets.getLibrary("assets");
			if (lib == null)
			{
				var names:Array<String> = [];
				@:privateAccess
				for (k in lime.utils.Assets.libraries.keys()) names.push(k);
				return "lib=null names=[" + names.join(",") + "]";
			}
			var n = 0;
			@:privateAccess
			for (k in lib.types.keys()) n++;
			return "lib ok types=" + n + " images=" + lib.list("IMAGE").length + " sounds=" + lib.list("SOUND").length
				+ " music=" + lib.list("MUSIC").length + " text=" + lib.list("TEXT").length;
		}
		catch (e:Dynamic) return "inspect failed: " + Std.string(e);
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
				if (diag != null) diag.text = cneDiag;
				haxe.Timer.delay(function() FlxG.switchState(next()), 2500);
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
