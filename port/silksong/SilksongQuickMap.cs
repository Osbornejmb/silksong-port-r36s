using System.Collections;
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
        // The stock quick-map display updates its labels and visibility after TryOpenQuickMap.
        yield return new WaitForSecondsRealtime(0.35f);
        if (!root) yield break;
        var renderers = root.GetComponentsInChildren<Renderer>(false);
        bool abyssDetail = zone == 37;
        float x0, y0, x1, y1, depth;
        Camera camera = null;
        foreach (var candidate in Camera.allCameras)
        {
            if (!candidate.enabled || !candidate.orthographic ||
                (candidate.name != "Map Camera" && candidate.name != "HudCamera")) continue;
            if (!Bounds(candidate, renderers, abyssDetail, out x0, out y0, out x1, out y1, out depth)) continue;
            if (camera == null || candidate.name == "Map Camera") camera = candidate;
        }
        if (camera == null || !Bounds(camera, renderers, abyssDetail, out x0, out y0, out x1, out y1, out depth))
        {
            yield break;
        }
        float width = x1 - x0;
        float height = y1 - y0;
        if (width <= 0.0001f || height <= 0.0001f)
        {
            yield break;
        }
        // Fit the room art inside the title and edge margins on every region.
        float fit = Mathf.Min(0.84f / width, 0.66f / height);
        // The Moss Grotto exit labels extend beyond the room art.
        if (zone == 13) fit = Mathf.Min(fit, 2.2f);
        var scale = root.localScale;
        root.localScale = new Vector3(scale.x * fit, scale.y * fit, scale.z);
        if (Bounds(camera, renderers, abyssDetail, out x0, out y0, out x1, out y1, out depth))
        {
            Vector3 center = new Vector3((x0 + x1) * 0.5f, (y0 + y1) * 0.5f, depth);
            Vector3 desired = new Vector3(0.5f, 0.48f, depth);
            root.position += camera.ViewportToWorldPoint(desired) - camera.ViewportToWorldPoint(center);
        }
    }

    static bool Bounds(Camera camera, Renderer[] renderers, bool abyssDetail, out float x0, out float y0,
        out float x1, out float y1, out float depth)
    {
        x0 = y0 = float.PositiveInfinity;
        x1 = y1 = float.NegativeInfinity;
        depth = 0;
        foreach (var renderer in renderers)
        {
            if (!renderer.enabled || renderer.forceRenderingOff ||
                (camera.cullingMask & (1 << renderer.gameObject.layer)) == 0) continue;
            if (renderer is MeshRenderer && renderer.GetComponent("TextMeshPro"))
            {
                var box = renderer.bounds;
                if (box.size.x <= 0f || box.size.y <= 0f) continue;
                for (int corner = 0; corner < 8; corner++)
                {
                    Vector3 p = camera.WorldToViewportPoint(box.center + Vector3.Scale(box.extents,
                        new Vector3((corner & 1) == 0 ? -1 : 1, (corner & 2) == 0 ? -1 : 1,
                            (corner & 4) == 0 ? -1 : 1)));
                    if (p.z < camera.nearClipPlane || p.z > camera.farClipPlane) continue;
                    x0 = Mathf.Min(x0, p.x);
                    y0 = Mathf.Min(y0, p.y);
                    x1 = Mathf.Max(x1, p.x);
                    y1 = Mathf.Max(y1, p.y);
                    depth = p.z;
                }
                continue;
            }
            var sprite = renderer as SpriteRenderer;
            if (!sprite || !sprite.sprite || sprite.color.a <= 0.01f ||
                !sprite.GetComponent("GameMapScene")) continue;
            if (abyssDetail && sprite.name.StartsWith("Abyss_09", System.StringComparison.Ordinal)) continue;
            // Tight sprite geometry excludes transparent padding when the atlas provides it.
            var transform = sprite.transform;
            foreach (var vertex in sprite.sprite.vertices)
            {
                var local = new Vector3(sprite.flipX ? -vertex.x : vertex.x,
                    sprite.flipY ? -vertex.y : vertex.y, 0f);
                Vector3 point = camera.WorldToViewportPoint(transform.TransformPoint(local));
                if (point.z < camera.nearClipPlane || point.z > camera.farClipPlane) continue;
                x0 = Mathf.Min(x0, point.x);
                y0 = Mathf.Min(y0, point.y);
                x1 = Mathf.Max(x1, point.x);
                y1 = Mathf.Max(y1, point.y);
                depth = point.z;
            }
        }
        return depth > 0;
    }
}

public sealed class SilksongQuickMapLayout : MonoBehaviour { }
