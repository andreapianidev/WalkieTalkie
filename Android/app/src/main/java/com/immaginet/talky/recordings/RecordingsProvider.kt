package com.immaginet.talky.recordings

import androidx.core.content.FileProvider
import com.immaginet.talky.R

/** Classe sua perche' il manifest ammette un solo provider per classe. */
class RecordingsProvider : FileProvider(R.xml.recording_paths)
