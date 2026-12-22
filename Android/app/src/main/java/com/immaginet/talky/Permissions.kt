package com.immaginet.talky

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat

/** Il permesso "dispositivi vicini" e quello delle notifiche si chiedono da Android 13: prima non esistono. */
private val asksPerFeature = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU

val walkiePermissions: Array<String> =
    if (asksPerFeature) arrayOf(Manifest.permission.RECORD_AUDIO, Manifest.permission.NEARBY_WIFI_DEVICES)
    else arrayOf(Manifest.permission.RECORD_AUDIO)

fun Context.holds(permission: String): Boolean =
    ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

fun Context.mayFindNearby(): Boolean = !asksPerFeature || holds(Manifest.permission.NEARBY_WIFI_DEVICES)

fun Context.mayNotify(): Boolean = !asksPerFeature || holds(Manifest.permission.POST_NOTIFICATIONS)
