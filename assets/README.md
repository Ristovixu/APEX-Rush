# Kenney-ассеты APEX RUSH

Найдены и перемещены **2772 исходных файла**: 491 GLB и 2281 PNG.
Полный список всех файлов, прежних и текущих путей, размеров и исходных SHA256:
`asset_inventory.json`. Старые пути отсчитываются от корня проекта до реорганизации.

| Пак | Найдено GLB | Найдено PNG | Исходная папка |
| --- | ---: | ---: | --- |
| Car Kit 3.1 | 50 | 54 | `kenney_car-kit/` |
| Racing Kit | 112 | 587 | `kenney_racing-kit/` |
| Nature Kit | 329 | 1640 | `kenney_nature-kit/` |

Каталоги с названием `GLTF format` содержали `.glb`, отдельных `.gltf` не было.

## Игровые имена

| ID игры | Файл | Модель Car Kit |
| --- | --- | --- |
| Vesper | `models/cars/vesper.glb` | hatchback-sports.glb |
| Kestrel | `models/cars/kestrel.glb` | sedan-sports.glb |
| Vortex | `models/cars/vortex.glb` | race-future.glb |
| Meridian | `models/cars/meridian.glb` | sedan.glb |
| Raptor | `models/cars/raptor.glb` | suv-luxury.glb |

Это пять дополнительных именованных копий, а не утраченные исходники.
При переезде GLB изменились относительные URI палитры `colormap.png`;
бинарная геометрия сохранена, исходные хеши в инвентаризации относятся к файлам до исправления URI.
Палитра: `textures/car-kit/Models/GLB format/Textures/colormap.png`.

`models/props/`: Racing Kit плюс cone/box/debris из Car Kit с префиксом `car-kit-`.
`models/nature/`: Nature Kit, включая пять выбранных вариантов деревьев.
`textures/`: все PNG, с сохранением подкаталогов и пространства имён паков для защиты от коллизий.
`licenses/`: три исходных файла лицензии CC0, не изменены.
Бочек в скачанных GLB нет; для них используется процедурный fallback.

Превью в `Previews/Isometric/Side` исключены из импорта `.gdignore`,
чтобы тысячи справочных картинок не попадали в игровой импорт/экспорт.
Остальные форматы остались в исходных папках Kenney, также исключённых из импорта.
Ничего не требуется скачивать для запуска поставленной сборки.
