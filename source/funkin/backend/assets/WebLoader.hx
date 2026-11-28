package funkin.backend.assets;

#if web
import lime.utils.AssetLibrary;
import lime.utils.AssetType;

/**
	Browsers cannot read a file on demand: a fetch and an image decode both finish
	later, while the engine asks for an asset at the moment it needs it.

	The one place where waiting is allowed is before a state switch. This walks the
	asset table and loads the folders the next state is going to use, reporting
	progress so the caller can show a bar.
**/
@:dox(hide)
class WebLoader
{

	/**
		The engine asks for assets by their plain path while the table keys them by
		the escaped id from the serialised manifest, so a lookup for
		assets/songs/x/song/Inst.ogg misses the entry stored as
		assets%2Fsongs%2Fx%2Fsong%2FInst.ogg. Every loaded asset is registered under
		the decoded path as well, which is what makes the audio, image and text
		lookups the game performs actually hit.
	**/
	/**
		Registers every cached entry under the url the library reports for it. The
		engine asks for assets by that url, while the cache is keyed by the manifest
		id, so without this the lookup misses and the sound comes back null even
		though the bytes are already in memory.
	**/
	@:noCompletion public static function aliasAll():Void
	{
		try
		{
			var lib = lime.utils.Assets.getLibrary("assets");
			if (lib == null) return;
			@:privateAccess
			for (id in lib.types.keys())
			{
				try
				{
					var url = lib.getPath(id);
					if (url == null || url == id) continue;
					if (lib.cachedImages.exists(id)) lib.cachedImages.set(url, lib.cachedImages.get(id));
					if (lib.cachedFonts.exists(id)) lib.cachedFonts.set(url, lib.cachedFonts.get(id));
					if (lib.cachedText.exists(id)) lib.cachedText.set(url, lib.cachedText.get(id));
					if (lib.cachedBytes.exists(id)) lib.cachedBytes.set(url, lib.cachedBytes.get(id));
					if (lib.cachedAudioBuffers.exists(id)) lib.cachedAudioBuffers.set(url, lib.cachedAudioBuffers.get(id));
				}
				catch (e:Dynamic) {}
			}
		}
		catch (e:Dynamic) {}
	}

	@:noCompletion private static function __aliasDecoded(lib:AssetLibrary, items:Array<{id:String, type:String}>):Void
	{
		@:privateAccess
		for (item in items)
		{
			var plain = StringTools.urlDecode(item.id);
			if (plain == item.id) continue;
			try
			{
				switch (item.type)
				{
					case AssetType.IMAGE:
						var v = lib.getImage(item.id);
						if (v != null) lib.cachedImages.set(plain, v);
					case AssetType.FONT:
						var v = lib.getFont(item.id);
						if (v != null) lib.cachedFonts.set(plain, v);
					case AssetType.TEXT:
						var v = lib.getText(item.id);
						if (v != null) lib.cachedText.set(plain, v);
					case AssetType.BINARY:
						var v = lib.getBytes(item.id);
						if (v != null) lib.cachedBytes.set(plain, v);
					default:
						var v = lib.getAudioBuffer(item.id);
						if (v != null) lib.cachedAudioBuffers.set(plain, v);
				}
			}
			catch (e:Dynamic) {}
		}
	}
	public static function preload(prefixes:Array<String>, onProgress:Int->Int->Void, done:Void->Void):Void
	{
		var lib:AssetLibrary = null;
		try
		{
			lib = lime.utils.Assets.getLibrary("assets");
		}
		catch (e:Dynamic) {}

		if (lib == null)
		{
			try
			{
				lib = openfl.utils.Assets.getLibrary("assets");
			}
			catch (e:Dynamic) {}
		}

		if (lib == null)
		{
			// nothing can be fetched without the library; report it as progress so the
			// loading state shows the failure instead of flickering past
			onProgress(0, 0);
			haxe.Timer.delay(done, 800);
			return;
		}

		// ids come straight out of the serialised manifest and keep their url
		// escaping, so assets%2Fsongs%2F... has to be decoded before it can be
		// compared with the folder prefixes the callers use
		function norm(id:String):String
		{
			var s = StringTools.urlDecode(id);
			if (s.substr(0, 7) == "assets/") s = s.substr(7);
			return s;
		}

		function wanted(id:String):Bool
		{
			if (id == null) return false;
			var clean = norm(id);
			for (p in prefixes)
				if (clean.substr(0, norm(p).length) == norm(p)) return true;
			return false;
		}

		// the table itself is walked rather than list(), because list() asks the same
		// table for each type in turn and adds a filter that has to agree with it
		function collect(target:AssetLibrary):Array<{id:String, type:String}>
		{
			var out:Array<{id:String, type:String}> = [];
			@:privateAccess
			for (id in target.types.keys())
			{
				var type:String = target.types.get(id);
				if (type == null || !wanted(id)) continue;
				out.push({id: id, type: type});
			}
			return out;
		}

		var items = collect(lib);
		if (items.length == 0)
		{
			// the named library can come back without entries on a build that inlined
			// its table, so every loaded library is tried before giving up
			var seen:Map<String, Bool> = [];
			@:privateAccess
			for (name in lime.utils.Assets.libraries.keys())
			{
				var other = lime.utils.Assets.getLibrary(name);
				if (other == null || other == lib) continue;
				for (item in collect(other))
					if (!seen.exists(item.id))
					{
						seen.set(item.id, true);
						items.push(item);
					}
			}
		}

		var ids = items;

		var total:Int = ids.length;
		if (total == 0)
		{
			onProgress(1, 1);
			done();
			return;
		}

		var loaded:Int = 0;
		var finished:Bool = false;

		function tick():Void
		{
			loaded++;
			onProgress(loaded, total);
			if (loaded >= total && !finished)
			{
				finished = true;
				__aliasDecoded(lib, ids);
				aliasAll();
				done();
			}
		}

		function track(fut:Dynamic):Void
		{
			if (fut == null)
			{
				tick();
				return;
			}
			try
			{
				fut.onComplete(function(_) tick());
				fut.onError(function(_) tick());
			}
			catch (e:Dynamic) tick();
		}

		onProgress(0, total);

		for (item in ids)
		{
			switch (item.type)
			{
				case AssetType.IMAGE: track(lib.loadImage(item.id));
				case AssetType.FONT: track(lib.loadFont(item.id));
				case AssetType.TEXT: track(lib.loadText(item.id));
				case AssetType.BINARY: track(lib.loadBytes(item.id));
				default: track(lib.loadAudioBuffer(item.id));
			}
		}
	}
}
#end
