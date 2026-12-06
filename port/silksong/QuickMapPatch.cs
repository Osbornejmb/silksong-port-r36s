using Mono.Cecil;
using Mono.Cecil.Cil;
using Mono.Cecil.Rocks;

namespace AsmPatch;

sealed class SilksongQuickMapPatch : Patch
{
    public override string Name => "silksong-quick-map";
    public override string Summary => "Fit the current region's quick map inside the screen";
    public override Kind Kind => Kind.Screen;
    public override bool OptIn => true;

    public override Result Run(Game game, bool apply)
    {
        var module = game.Load("Assembly-CSharp")?.MainModule;
        var map = module?.GetType("GameMap");
        if (map == null) return Result.NotApplicable("Silksong GameMap missing");
        var open = map.Methods.Single(m => m.Name == "TryOpenQuickMap");
        var disable = map.Methods.Single(m => m.Name == "DisableAllAreas");
        if (open.Body.Instructions.Any(i => i.Operand is MethodReference m &&
            m.DeclaringType.Name == "SilksongQuickMap" && m.Name == "Fit"))
            return new Result { Outcome = Outcome.AlreadyApplied };
        var helper = game.Load("SilksongQuickMap")?.MainModule;
        var type = helper?.GetType("SilksongQuickMap");
        if (type == null) return Result.Failed("Quick-map helper is missing from the managed input");
        var zone = open.Body.Variables[0];
        var getZone = open.Body.Instructions.Single(i => i.Operand is MethodReference m &&
            m.Name == "GetCurrentMapZone");
        var setup = open.Body.Instructions.Single(i => i.Operand is MethodReference m &&
            m.Name == "SetupMapMarkers");
        if (((MethodReference)getZone.Operand).ReturnType.FullName != zone.VariableType.FullName ||
            setup.Next?.OpCode != OpCodes.Ldc_I4_1 || setup.Next.Next?.OpCode != OpCodes.Ret)
            return Result.Failed("Unexpected Silksong quick-map layout");
        var result = new Result { Outcome = Outcome.Applied };
        result.Details.Add("Sizes the active region on a successful quick-map open");
        if (!apply) return result;

        var transform = open.Body.Instructions.Select(i => i.Operand).OfType<MethodReference>()
            .First(m => m.Name == "get_transform");
        open.Body.SimplifyMacros();
        var il = open.Body.GetILProcessor();
        var point = setup;
        foreach (var step in new[] {
            il.Create(OpCodes.Ldarg_0), il.Create(OpCodes.Call, transform),
            il.Create(OpCodes.Ldloc, zone),
            il.Create(OpCodes.Call, module.ImportReference(type.Methods.Single(m => m.Name == "Fit")))
        })
        {
            il.InsertAfter(point, step);
            point = step;
        }
        open.Body.OptimizeMacros();
        il = disable.Body.GetILProcessor();
        var first = disable.Body.Instructions[0];
        il.InsertBefore(first, il.Create(OpCodes.Ldarg_0));
        il.InsertBefore(first, il.Create(OpCodes.Call, transform));
        il.InsertBefore(first, il.Create(OpCodes.Call, module.ImportReference(type.Methods.Single(m => m.Name == "Cancel"))));
        game.MarkChanged(module.Assembly);
        return result;
    }
}
