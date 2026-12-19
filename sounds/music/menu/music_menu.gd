extends AudioStreamPlayer
## Fachada da música do menu: quem toca é o autoload Audio (player único de música).
## Este nó não tem stream próprio e nunca toca.


func play_if_stopped() -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_track(audio.TRACK_MENU)


## Some com a música do menu (se for ela a que toca); a próxima cena pede a sua faixa.
func stop_music() -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio and audio.current_track() == audio.TRACK_MENU:
		audio.fade_out_music()
