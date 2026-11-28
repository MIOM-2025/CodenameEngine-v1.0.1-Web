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
			var libs = __libraries();
			var targets = __aliasTargets();
			for (lib in libs)
			{
				@:privateAccess
				for (id in lib.types.keys())
				{
					var kind:String = lib.types.get(id);
					if (kind == null) continue;
					var keys = __keys(id, lib.getPath(id));
					for (k in keys) __copy(lib, lib, id, k, kind);
					for (t in targets)
						if (t != lib)
						{
							for (k in keys) __copy(lib, t, id, k, kind);
							__typeAlias(t, keys, kind);
						}
				}
			}
		}
		catch (e:Dynamic) {}
	}

	/**
		The engine keeps its own list under the name "default" and the manifest
		libraries live inside that list, so every lookup that asked lime for
		"assets" used to come back null.
	**/
	@:noCompletion private static function __libraries():Array<AssetLibrary>
	{
		var out:Array<AssetLibrary> = [];
		function add(l:AssetLibrary):Void
		{
			if (l == null) return;
			for (e in out) if (e == l) return;
			out.push(l);
		}

		// openfl registers a proxy under "default" but the real manifest libraries
		// live in the engine's tree, and that tree is what a lookup walks through
		try
		{
			var tree = Paths.assetsTree;
			if (tree != null)
			{
				for (l in tree.libraries) add(l);
				add(tree);
			}
		}
		catch (e:Dynamic) {}

		try
		{
			@:privateAccess
			for (name in lime.utils.Assets.libraries.keys()) add(lime.utils.Assets.getLibrary(name));
		}
		catch (e:Dynamic) {}

		return out;
	}

	/**
		The lookup chain ends in the engine's tree, so every cached buffer is also
		registered there under the plain path the game asks for.
	**/
	@:noCompletion private static function __aliasTargets():Array<AssetLibrary>
	{
		var out:Array<AssetLibrary> = [];
		function add(l:AssetLibrary):Void
		{
			if (l == null) return;
			for (e in out) if (e == l) return;
			out.push(l);
		}

		add(__defaultLibrary());
		try
		{
			add(Paths.assetsTree);
		}
		catch (e:Dynamic) {}

		return out;
	}

	@:noCompletion private static function __keys(id:String, url:String):Array<String>
	{
		var keys:Array<String> = [id];
		if (url != null && url != id) keys.push(url);
		var plain = StringTools.urlDecode(id);
		if (plain != id) keys.push(plain);
		if (plain.substr(0, 7) == "assets/") keys.push(plain.substr(7));
		return keys;
	}

	/**
		The lookup asks lime's table whether the id exists before it ever reaches a
		cache, so the plain path has to be an entry as well or exists() says no.
	**/
	@:noCompletion private static function __typeAlias(lib:AssetLibrary, keys:Array<String>, kind:String):Void
	{
		try
		{
			@:privateAccess
			for (k in keys)
				if (!lib.types.exists(k)) lib.types.set(k, cast kind);
		}
		catch (e:Dynamic) {}
	}

	/**
		The engine looks assets up in openfl's cache before the library table, so the
		loaded sound and bitmap are also stored there under every path the game asks
		for. Without this a cached buffer is still invisible to Assets.getSound.
	**/
	@:noCompletion private static function __exposeOpenFl(src:AssetLibrary, id:String, kind:String, keys:Array<String>):Void
	{
		try
		{
			switch (kind)
			{
				case AssetType.MUSIC, AssetType.SOUND:
					@:privateAccess
					for (_once in 0...1)
					{
						var buffer = src.cachedAudioBuffers.get(id);
						if (buffer == null) return;
						var sound = openfl.media.Sound.fromAudioBuffer(buffer);
						if (sound == null) return;
						for (k in keys) openfl.utils.Assets.cache.setSound(k, sound);
					}
				case AssetType.IMAGE:
					@:privateAccess
					for (_once in 0...1)
					{
						var image = src.cachedImages.get(id);
						if (image == null) return;
						var bitmap = openfl.display.BitmapData.fromImage(image);
						if (bitmap == null) return;
						for (k in keys) openfl.utils.Assets.cache.setBitmapData(k, bitmap);
					}
				default:
			}
		}
		catch (e:Dynamic) {}
	}

	/**
		Counters for the loading screen: how many entries actually finished, how many
		failed, and the first id that failed. They are read by WebLoadingState.
	**/
	@:noCompletion public static var lastOk:Int = 0;
	@:noCompletion public static var lastFailed:Int = 0;
	@:noCompletion public static var lastFailedId:String = "";
	@:noCompletion public static var lastFailImage:Int = 0;
	@:noCompletion public static var lastFailSound:Int = 0;
	@:noCompletion public static var lastFailText:Int = 0;
	@:noCompletion public static var lastFailOther:Int = 0;
	@:noCompletion public static var lastFailedMsg:String = "";

	@:noCompletion public static function countFail(kind:String):Void
	{
		switch (kind)
		{
			case AssetType.IMAGE: lastFailImage++;
			case AssetType.MUSIC, AssetType.SOUND: lastFailSound++;
			case AssetType.TEXT, AssetType.BINARY: lastFailText++;
			default: lastFailOther++;
		}
	}

	@:noCompletion private static function __defaultLibrary():AssetLibrary
	{
		var def:AssetLibrary = null;
		try
		{
			def = lime.utils.Assets.getLibrary("default");
		}
		catch (e:Dynamic) {}

		if (def == null)
		{
			try
			{
				def = openfl.utils.Assets.getLibrary("default");
			}
			catch (e:Dynamic) {}
		}

		return def;
	}

	@:noCompletion private static function __copy(src:AssetLibrary, dst:AssetLibrary, from:String, to:String, kind:String):Void
	{
		try
		{
			// metadata applies to the statement it decorates, so the private caches
			// are reached from inside a loop that runs once
			@:privateAccess
			for (_once in 0...1)
			{
				switch (kind)
				{
					case AssetType.IMAGE:
						var v = src.cachedImages.get(from);
						if (v != null) dst.cachedImages.set(to, v);
					case AssetType.FONT:
						var v = src.cachedFonts.get(from);
						if (v != null) dst.cachedFonts.set(to, v);
					case AssetType.TEXT:
						var v = src.cachedText.get(from);
						if (v != null) dst.cachedText.set(to, v);
					case AssetType.BINARY:
						var v = src.cachedBytes.get(from);
						if (v != null) dst.cachedBytes.set(to, v);
					default:
						var v = src.cachedAudioBuffers.get(from);
						if (v != null) dst.cachedAudioBuffers.set(to, v);
				}
			}
		}
		catch (e:Dynamic) {}
	}
	public static function preload(prefixes:Array<String>, onProgress:Int->Int->Void, done:Void->Void):Void
	{
		lastOk = 0;
		lastFailed = 0;
		lastFailedId = "";
		lastFailImage = 0;
		lastFailSound = 0;
		lastFailText = 0;
		lastFailOther = 0;
		lastFailedMsg = "";

		var libs = __libraries();

		if (libs.length == 0)
		{
			// nothing can be fetched without a library; report it as progress so the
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

		// the build also writes the flat id list to asset-ids.js, because the table
		// itself can come back empty from an inlined manifest; that list is read
		// synchronously and needs no fetch, so it is the reliable source
		function fromExport():Array<{id:String, type:String}>
		{
			var out:Array<{id:String, type:String}> = [];
			try
			{
				var win:Dynamic = js.Browser.window;
				var list:Dynamic = Reflect.field(win, "__CNE_ASSETS");
				if (list == null) return out;
				var arr:Array<Dynamic> = cast list;
				for (entry in arr)
				{
					var id:String = Reflect.field(entry, "id");
					var kind:String = Reflect.field(entry, "t");
					if (id == null || id == "" || kind == null) continue;
					if (!wanted(id)) continue;
					out.push({id: id, type: kind});
				}
			}
			catch (e:Dynamic) {}
			return out;
		}

		function collectAll():Array<{id:String, type:String}>
		{
			var out:Array<{id:String, type:String}> = [];
			var seen:Map<String, Bool> = [];
			for (l in libs)
				for (item in collect(l))
					if (!seen.exists(item.id))
					{
						seen.set(item.id, true);
						out.push(item);
					}
			return out;
		}

		function ownerOf(id:String):AssetLibrary
		{
			for (l in libs)
				if (l.getPath(id) != null) return l;
			return libs[0];
		}

		var items = fromExport();
		if (items.length == 0) items = collectAll();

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

		function finishAll():Void
		{
			if (finished) return;
			finished = true;
			var targets = __aliasTargets();
			for (item in ids)
			{
				var owner = ownerOf(item.id);
				if (owner == null) continue;
				var keys = __keys(item.id, owner.getPath(item.id));
				for (k in keys) __copy(owner, owner, item.id, k, item.type);
				__exposeOpenFl(owner, item.id, item.type, keys);
				for (t in targets)
					if (t != owner)
					{
						for (k in keys) __copy(owner, t, item.id, k, item.type);
						__typeAlias(t, keys, item.type);
					}
			}
			aliasAll();
			done();
		}

		function tick():Void
		{
			loaded++;
			onProgress(loaded, total);
			if (loaded >= total) finishAll();
		}

		// a stalled audio element must not keep the loader open, otherwise no asset
		// is registered and every lookup in the next state comes back empty
		haxe.Timer.delay(finishAll, 8000);

		function track(fut:Dynamic, item:{id:String, type:String}):Void
		{
			if (fut == null)
			{
				lastFailed++;
				countFail(item.type);
				if (lastFailedId == "") lastFailedId = StringTools.urlDecode(item.id);
				tick();
				return;
			}
			try
			{
				fut.onComplete(function(_)
				{
					lastOk++;
					tick();
				});
				fut.onError(function(_)
				{
					lastFailed++;
					countFail(item.type);
					if (lastFailedId == "") lastFailedId = StringTools.urlDecode(item.id);
					tick();
				});
			}
			catch (e:Dynamic)
			{
				lastFailed++;
				countFail(item.type);
				tick();
			}
		}

		onProgress(0, total);

		var audioQueue:Array<{id:String, type:String}> = [];

		for (item in ids)
		{
			if (item.type == AssetType.MUSIC || item.type == AssetType.SOUND)
			{
				audioQueue.push(item);
				continue;
			}

			var owner = ownerOf(item.id);
			if (owner == null)
			{
				tick();
				continue;
			}

			switch (item.type)
			{
				case AssetType.IMAGE: track(owner.loadImage(item.id), item);
				case AssetType.FONT: track(owner.loadFont(item.id), item);
				case AssetType.TEXT: track(owner.loadText(item.id), item);
				case AssetType.BINARY: track(owner.loadBytes(item.id), item);
				default: tick();
			}
		}

		// a browser only allows a handful of audio elements to load from one origin;
		// firing every track at once makes most of them fail, so they go in a window
		var audioIndex = 0;
		var pumpAudio:Void->Void = null;
		pumpAudio = function()
		{
			if (audioIndex >= audioQueue.length) return;
			var item = audioQueue[audioIndex++];
			var owner = ownerOf(item.id);
			if (owner == null)
			{
				tick();
				pumpAudio();
				return;
			}

			var fut:Dynamic = null;
			try
			{
				fut = owner.loadAudioBuffer(item.id);
			}
			catch (e:Dynamic) {}

			if (fut == null)
			{
				lastFailed++;
				countFail(item.type);
				if (lastFailedId == "") lastFailedId = StringTools.urlDecode(item.id);
				tick();
				pumpAudio();
				return;
			}

			try
			{
				fut.onComplete(function(_)
				{
					lastOk++;
					tick();
					pumpAudio();
				});
				fut.onError(function(msg)
				{
					lastFailed++;
					countFail(item.type);
					if (lastFailedId == "") lastFailedId = StringTools.urlDecode(item.id);
					lastFailedMsg = Std.string(msg);
					tick();
					pumpAudio();
				});
			}
			catch (e:Dynamic)
			{
				lastFailed++;
				countFail(item.type);
				tick();
				pumpAudio();
			}
		};

		for (i in 0...3) pumpAudio();
	}
}
#end
