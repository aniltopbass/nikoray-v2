package com.nikoray.nikoray

import org.json.JSONException
import org.json.JSONObject

/** "Özel JSON" profiles: a whole Xray or sing-box config, or a single outbound of either. */
object CustomConfig {
    fun parse(text: String): JSONObject =
        try {
            JSONObject(text)
        } catch (e: JSONException) {
            throw IllegalArgumentException("JSON okunamadı", e)
        }

    /** Removes [names] in any letter case: the Go engines match JSON keys case-insensitively. */
    fun drop(
        root: JSONObject,
        vararg names: String,
    ) = root.keys().asSequence().toList()
        .filter { k -> names.any { it.equals(k, ignoreCase = true) } }
        .forEach { root.remove(it) }

    /** sing-box outbounds have a `type`, Xray ones a `protocol`. */
    fun isSingBox(text: String): Boolean {
        val root =
            try {
                JSONObject(text)
            } catch (_: JSONException) {
                return false // the Xray path reports the error
            }
        val first = root.optJSONArray("outbounds")?.optJSONObject(0) ?: root
        return first.has("type") && !first.has("protocol")
    }
}
