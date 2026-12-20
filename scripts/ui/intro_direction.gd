extends Resource
## Timing shared by the office introduction and both parking call routes.
@export_group("Office")
@export_range(1.0, 1.06, .001) var building_zoom := 1.012
@export_range(.1, 1., .01) var office_fade := .22
@export_group("Sister's call")
@export_range(.1, 2., .05) var fade_in := .5
@export_range(0., 2., .05) var establish := .5
@export_range(1., 1.12, .005) var hospital_zoom := 1.08
@export_range(0., 2., .05) var hospital_hold := .5
@export_range(.1, 1.5, .05) var crossfade := .4
@export_range(1., 1.08, .001) var parking_zoom := 1.019
@export_range(.1, 1.2, .05) var close_phone := .5
@export_range(0., 2., .05) var reaction_pause := .5
@export_group("First ride")
@export_range(.1, .8, .05) var tutorial_fade := .3
@export_range(0., 2., .05) var movement_hold := .65
@export_range(0., 2., .05) var starter_delay := .4
@export_range(0., 2., .05) var throttle_delay := .5
