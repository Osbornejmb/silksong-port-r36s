using System;
using System.Collections;
using System.Collections.Generic;
using UnityEngine;

public static class SilksongQuickMap
{
    public static void Cancel(Transform root)
    {
        var layout = root.GetComponent<SilksongQuickMapLayout>();
        if (layout) layout.StopAllCoroutines();
    }

    public static void Fit(Transform root, int zone)
    {
        var layout = root.GetComponent<SilksongQuickMapLayout>();
        if (!layout) layout = root.gameObject.AddComponent<SilksongQuickMapLayout>();
        layout.StopAllCoroutines();
        layout.StartCoroutine(FitAfterOpen(root, zone));
    }

    static IEnumerator FitAfterOpen(Transform root, int zone)
    {
        // The stock quick map updates labels and visibility after TryOpenQuickMap.
        yield return new WaitForSecondsRealtime(0.35f);
        if (!root) yield break;

        var roomSprites = new List<SpriteRenderer>();
        var labels = new List<Renderer>();
        Transform island = null;
        foreach (var renderer in root.GetComponentsInChildren<Renderer>())
        {
            if (!renderer.enabled || renderer.forceRenderingOff) continue;
            if (renderer is SpriteRenderer sprite && sprite.sprite && sprite.color.a > 0.01f)
            {
                for (var parent = sprite.transform; parent && parent != root; parent = parent.parent)
                {
                    if (!parent.GetComponent("GameMapScene")) continue;
                    // Keep the stock close-up of the Abyss's upper rooms.
                    if (zone != 37 || !parent.name.StartsWith("Abyss_09", StringComparison.Ordinal))
                    {
                        roomSprites.Add(sprite);
                        for (var group = parent; !island && group && group != root; group = group.parent)
                        {
                            if (group.GetComponent("GameMapIsolatedSceneGroup")) island = group;
                        }
                    }
                    break;
                }
            }
            else if (renderer is MeshRenderer && renderer.GetComponent("TextMeshPro"))
            {
                labels.Add(renderer);
            }
        }

        Camera camera = null;
        var art = new ViewBounds();
        int bestCount = 0;
        foreach (var candidate in Camera.allCameras)
        {
            if (!candidate.enabled || !candidate.orthographic ||
                (candidate.name != "Map Camera" && candidate.name != "HudCamera")) continue;
            var bounds = new ViewBounds();
            int count = 0;
            foreach (var sprite in roomSprites)
            {
                if (!VisibleTo(candidate, sprite)) continue;
                var spriteBounds = SpriteBounds(candidate, sprite);
                if (!spriteBounds.Valid) continue;
                bounds.Include(spriteBounds.Min);
                bounds.Include(spriteBounds.Max);
                count++;
            }
            if (!bounds.Valid || count < bestCount ||
                (count == bestCount && camera && camera.name == "Map Camera")) continue;
            camera = candidate;
            art = bounds;
            bestCount = count;
        }
        if (!camera) yield break;

        var center = (art.Min + art.Max) * 0.5f;
        var artExtent = (art.Max - art.Min) * 0.5f;
        var extent = artExtent;
        var visible = art;
        // Keep nearby room labels inside the margins without letting a distant label
        // move the art off-center or shrink an entire region to make room for it.
        foreach (var label in labels)
        {
            if (!VisibleTo(camera, label)) continue;
            var bounds = BoxBounds(camera, label.bounds);
            if (!bounds.Valid || bounds.Max.x < art.Min.x - artExtent.x * 0.25f ||
                bounds.Min.x > art.Max.x + artExtent.x * 0.25f ||
                bounds.Max.y < art.Min.y - artExtent.y * 0.25f ||
                bounds.Min.y > art.Max.y + artExtent.y * 0.25f) continue;
            extent.x = Mathf.Max(extent.x, Mathf.Max(center.x - bounds.Min.x, bounds.Max.x - center.x));
            extent.y = Mathf.Max(extent.y, Mathf.Max(center.y - bounds.Min.y, bounds.Max.y - center.y));
            visible.Include(bounds.Min);
            visible.Include(bounds.Max);
        }

        float fit = Mathf.Min(0.42f / extent.x, 0.33f / extent.y);
        // Some Moss Grotto exit labels lie outside the active room art.
        if (zone == 13) fit = Mathf.Min(fit, 2.2f);
        var desired = new Vector3(0.5f, 0.48f, center.z);
        // Prefer the framing from the full-map captures, then limit it against
        // the room sprites, backdrop and labels in the current discovery state.
        if (island && island.name == "Bay_Island_Clam")
            FitIslandArt(IslandBounds(camera, island, visible), center, new Vector2(0.45f, 0.20f),
                new Vector2(0.91f, 0.75f), ref desired, ref fit);
        else if (island && island.name == "Bay_Island_Test")
            FitIslandArt(IslandBounds(camera, island, visible), center, new Vector2(0.26f, 0.39f),
                new Vector2(0.72f, 0.48f), ref desired, ref fit);

        var artCenter = root.InverseTransformPoint(camera.ViewportToWorldPoint(center));
        var scale = root.localScale;
        root.localScale = new Vector3(scale.x * fit, scale.y * fit, scale.z);
        root.position += camera.ViewportToWorldPoint(desired) - root.TransformPoint(artCenter);
    }

    static ViewBounds IslandBounds(Camera camera, Transform island, ViewBounds visible)
    {
        foreach (var sprite in island.GetComponentsInChildren<SpriteRenderer>())
        {
            if (!sprite.enabled || sprite.forceRenderingOff || !sprite.sprite ||
                sprite.color.a <= 0.01f || !VisibleTo(camera, sprite)) continue;
            var bounds = SpriteBounds(camera, sprite);
            if (!bounds.Valid) continue;
            visible.Include(bounds.Min);
            visible.Include(bounds.Max);
        }
        return visible;
    }

    static void FitIslandArt(ViewBounds visible, Vector3 center, Vector2 capturedMin,
        Vector2 capturedMax, ref Vector3 desired, ref float fit)
    {
        var capturedSize = capturedMax - capturedMin;
        float zoom = Mathf.Min(0.84f / capturedSize.x, 0.66f / capturedSize.y);
        var capturedCenter = (capturedMin + capturedMax) * 0.5f;
        var offset = capturedCenter - new Vector2(desired.x, desired.y);

        // The baseline fit maps center to desired. Measure live distances from
        // the preferred visual anchor in that baseline, before increasing zoom.
        var min = (visible.Min - center) * fit;
        var max = (visible.Max - center) * fit;
        zoom = LimitZoom(zoom, offset.x - min.x, desired.x - 0.03f);
        zoom = LimitZoom(zoom, max.x - offset.x, 0.97f - desired.x);
        zoom = LimitZoom(zoom, offset.y - min.y, desired.y - 0.06f);
        zoom = LimitZoom(zoom, max.y - offset.y, 0.84f - desired.y);
        desired.x -= offset.x * zoom;
        desired.y -= offset.y * zoom;
        fit *= zoom;
    }

    static float LimitZoom(float zoom, float distance, float room)
    {
        return distance > 0f ? Mathf.Min(zoom, room / distance) : zoom;
    }

    static bool VisibleTo(Camera camera, Renderer renderer)
    {
        return (camera.cullingMask & (1 << renderer.gameObject.layer)) != 0;
    }

    static ViewBounds SpriteBounds(Camera camera, SpriteRenderer sprite)
    {
        if (sprite.drawMode != SpriteDrawMode.Simple) return BoxBounds(camera, sprite.bounds);
        // Tight sprite geometry omits transparent padding when the atlas provides it.
        var bounds = new ViewBounds();
        foreach (var vertex in sprite.sprite.vertices)
        {
            var local = new Vector3(sprite.flipX ? -vertex.x : vertex.x,
                sprite.flipY ? -vertex.y : vertex.y, 0f);
            bounds.Project(camera, sprite.transform.TransformPoint(local));
        }
        return bounds.Valid ? bounds : BoxBounds(camera, sprite.bounds);
    }

    static ViewBounds BoxBounds(Camera camera, Bounds box)
    {
        var bounds = new ViewBounds();
        for (int corner = 0; corner < 8; corner++)
        {
            bounds.Project(camera, box.center + Vector3.Scale(box.extents,
                new Vector3((corner & 1) == 0 ? -1 : 1, (corner & 2) == 0 ? -1 : 1,
                    (corner & 4) == 0 ? -1 : 1)));
        }
        return bounds;
    }

    struct ViewBounds
    {
        public Vector3 Min, Max;
        bool included;

        public bool Valid => included && Max.x - Min.x > 0.0001f && Max.y - Min.y > 0.0001f;

        public void Project(Camera camera, Vector3 worldPoint)
        {
            var point = camera.WorldToViewportPoint(worldPoint);
            if (point.z >= camera.nearClipPlane && point.z <= camera.farClipPlane) Include(point);
        }

        public void Include(Vector3 point)
        {
            Min = included ? Vector3.Min(Min, point) : point;
            Max = included ? Vector3.Max(Max, point) : point;
            included = true;
        }
    }
}

public sealed class SilksongQuickMapLayout : MonoBehaviour { }
