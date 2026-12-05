---
type: object
cluster: widget
universe: live
status: verified
entity: Core/WidgetPictureDeriver.swift
description: The square picture a widget shows - widgetPicId, framed separately from the main picture
verified: 2026-12-05
commit: 5acae5fe
---

# Widget picture

The square photo a widget tile shows: a separate picture file whose UUID is `Person.widgetPicId`, framed from the original by its own crop (`widgetPicCrop`). Until framed by hand, `WidgetPictureDeriver` proposes the main picture's centred square.

## Why this shape

Widget tiles are small squares while the main picture is a tall rectangle, so the widget needs its own framing; rendering it from the original (not the main picture) keeps detail. It is stored small (at most 480 px) because the widget never shows it above about 56 pt, and the widget decodes it to a 256 px thumbnail so the extension stays inside its memory limit.

## Shape

- Default framing, max side 480 px: `Core/WidgetPictureDeriver.swift:5-18`; applied in the editor at `GrowingUp/Presentation/PersonEditorPresenter+Photos.swift:109-114`
- Stored square, circle masked only at display: `GrowingUp/Scenes/EditPerson/ImageCapture/CropShape.swift:28-41`
- Widget decode at 256 px: `Core/EntityGateway/Cache/ImagesCache.swift:45-47`
- A widget picture that is the primary photo's portrait follows a reframe: `GrowingUp/Presentation/PersonEditorPresenter+Photos.swift:101`
- Restore resets it to the new primary when the old primary is gone: `Core/Entities/BackupPerson.swift:56-63`

## Connected to

- **owns:** one file in [photo-files](../people-data/photo-files.md)
- **owned-by:** [person](../people-data/person.md)
- **joins:** [widget-person](widget-person.md) (becomes `tilePicture`)
- **looks-like-but-is-not:** the main picture `appPicId`; the mosaic's tile thumbnails (`ThumbnailCache`, app only)

## If you change this

- **Hits:** the 480 / 256 sizes together; `hasPhoto` (a widget picture alone counts as a photo, `Core/Entities/Person.swift:64-66`); backup picture lists.
- **Does not hit:** the photo timeline; the store schema.

## Surfaces

| Surface | Role |
|---|---|
| person editor | writes |
| widget | reads |

## See

- Source: [WidgetPictureDeriver.swift](../../../../Core/WidgetPictureDeriver.swift)
