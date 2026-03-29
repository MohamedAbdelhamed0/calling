package com.Calling.calling

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
	private var multicastHelper: MulticastLockHelper? = null
	private val channelName = "com.calling/multicast"

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)

		multicastHelper = MulticastLockHelper(this)

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
			.setMethodCallHandler { call, result ->
				when (call.method) {
					"acquire" -> {
						result.success(multicastHelper?.acquire() == true)
					}

					"release" -> {
						multicastHelper?.release()
						result.success(true)
					}

					else -> result.notImplemented()
				}
			}
	}

	override fun onDestroy() {
		multicastHelper?.release()
		multicastHelper = null
		super.onDestroy()
	}
}
