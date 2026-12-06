using Mono.Cecil;
using Mono.Cecil.Cil;
using Mono.Cecil.Rocks;

namespace AsmPatch;

sealed class SilksongNativeUi : Patch
{
    public override string Name => "silksong-native-ui";
    public override string Summary => "Enable the matched world viewport and fit inventory descriptions";
    public override Kind Kind => Kind.Screen;
    public override bool OptIn => true;

    public override Result Run(Game game, bool apply)
    {
        var module = game.Load("Assembly-CSharp")?.MainModule;
        var camera = module?.GetType("CameraRenderScaled");
        var inventory = module?.GetType("InventoryItemManager");
        if (camera == null || inventory == null)
            return Result.NotApplicable("Silksong camera or inventory types missing");
        if (inventory.Methods.Any(m => m.Name == "FitR36SDescription"))
        {
            var installed = new Result { Outcome = Outcome.AlreadyApplied };
            installed.Details.Add("Matched world viewport and inventory description fit");
            return installed;
        }

        var clear = camera.Methods.SingleOrDefault(m => m.Name == "Clear" && m.HasBody);
        var init = camera.Methods.SingleOrDefault(m => m.Name == ".cctor" && m.HasBody);
        var resolution = camera.Fields.SingleOrDefault(f => f.Name == "Resolution" && f.IsStatic);
        var constructor = clear?.Body.Instructions.Select(i => i.Operand).OfType<MethodReference>()
            .SingleOrDefault(m => m.Name == ".ctor" && m.DeclaringType.FullName == resolution?.FieldType.FullName &&
                m.Parameters.Select(p => p.ParameterType.Name).SequenceEqual(new[] { "Int32", "Int32" }));
        var description = inventory.Fields.SingleOrDefault(f => f.Name == "descriptionText");
        var selectedDisplay = inventory.Methods.SingleOrDefault(m => m.Name == "SetDisplay" && m.HasBody &&
            m.Parameters.Count == 1 && m.Parameters[0].ParameterType.Name == "InventoryItemSelectable");
        var text = module.GetType("TMProOld.TMP_Text");
        var collectable = module.GetType("InventoryItemCollectable");
        var item = collectable?.Methods.SingleOrDefault(m => m.Name == "get_Item" && m.Parameters.Count == 0);
        var canConsume = item?.ReturnType.Resolve()?.Methods.SingleOrDefault(m => m.Name == "IsConsumable" &&
            m.Parameters.Count == 0 && m.ReturnType.MetadataType == MetadataType.Boolean);
        var scale = text?.Fields.SingleOrDefault(f => f.Name == HollowKnightText.ScaleField && f.IsAssembly);
        MethodDefinition TextApi(string name, int count) =>
            text?.Methods.SingleOrDefault(m => m.Name == name && !m.IsStatic && m.Parameters.Count == count);
        var getSize = TextApi("get_fontSize", 0);
        var setSize = TextApi("set_fontSize", 1);
        var autoSize = TextApi("set_enableAutoSizing", 1);
        var objectAlive = module.GetMemberReferences().OfType<MethodReference>().FirstOrDefault(m =>
            m.DeclaringType.FullName == "UnityEngine.Object" && m.Name == "op_Implicit" && m.Parameters.Count == 1);

        var descriptionUpdate = selectedDisplay?.Body.Instructions.LastOrDefault(i =>
            i.Operand is MethodReference m && m.Name == "set_text" && i.Next?.OpCode == OpCodes.Ret);
        var initReturn = init?.Body.Instructions.LastOrDefault();
        if (constructor == null || initReturn?.OpCode != OpCodes.Ret || descriptionUpdate == null ||
            description?.FieldType.FullName != "TMProOld.TextMeshPro" || scale == null ||
            getSize == null || setSize == null || autoSize == null || canConsume == null || objectAlive == null)
            return Result.Failed("Unexpected Silksong camera or inventory shape, or hk-text is missing");

        var result = new Result { Outcome = Outcome.Applied };
        result.Details.Add("Matched world viewport and inventory description fit");
        if (!apply) return result;

        var ts = module.TypeSystem;
        var env = new MethodReference("GetEnvironmentVariable", ts.String,
            new TypeReference("System", "Environment", module, ts.CoreLibrary));
        env.Parameters.Add(new ParameterDefinition(ts.String));
        var equals = new MethodReference("op_Equality", ts.Boolean, ts.String);
        equals.Parameters.Add(new ParameterDefinition(ts.String));
        equals.Parameters.Add(new ParameterDefinition(ts.String));
        var il = init.Body.GetILProcessor();
        foreach (var instruction in new[]
        {
            il.Create(OpCodes.Ldstr, "SILKSONG_WORLD_SIZE"), il.Create(OpCodes.Call, env),
            il.Create(OpCodes.Ldstr, "352x220"), il.Create(OpCodes.Call, equals),
            il.Create(OpCodes.Brfalse, initReturn),
            il.Create(OpCodes.Ldc_I4, 352), il.Create(OpCodes.Ldc_I4, 220),
            il.Create(OpCodes.Newobj, constructor), il.Create(OpCodes.Stsfld, resolution)
        }) il.InsertBefore(initReturn, instruction);

        var fit = new MethodDefinition("FitR36SDescription", MethodAttributes.Private, ts.Void);
        fit.Parameters.Add(new ParameterDefinition("selected", ParameterAttributes.None,
            selectedDisplay.Parameters[0].ParameterType));
        inventory.Methods.Add(fit);
        fit.Body.InitLocals = true;
        var baseSize = new VariableDefinition(ts.Single);
        fit.Body.Variables.Add(baseSize);
        il = fit.Body.GetILProcessor();
        var large = il.Create(OpCodes.Ldc_R4, 1.65f);
        var drop = il.Create(OpCodes.Pop);
        var store = il.Create(OpCodes.Stfld, scale);
        il.Emit(OpCodes.Ldarg_0); il.Emit(OpCodes.Ldfld, description);
        il.Emit(OpCodes.Callvirt, getSize); il.Emit(OpCodes.Stloc, baseSize);
        il.Emit(OpCodes.Ldarg_0); il.Emit(OpCodes.Ldfld, description);
        il.Emit(OpCodes.Ldarg_1); il.Emit(OpCodes.Isinst, collectable);
        il.Emit(OpCodes.Dup); il.Emit(OpCodes.Brfalse, drop);
        il.Emit(OpCodes.Callvirt, item);
        il.Emit(OpCodes.Dup); il.Emit(OpCodes.Call, objectAlive); il.Emit(OpCodes.Brfalse, drop);
        il.Emit(OpCodes.Callvirt, module.ImportReference(canConsume)); il.Emit(OpCodes.Brfalse, large);
        il.Emit(OpCodes.Ldc_R4, 1.25f); il.Emit(OpCodes.Br, store);
        il.Append(drop); il.Append(large); il.Append(store);
        il.Emit(OpCodes.Ldarg_0); il.Emit(OpCodes.Ldfld, description);
        il.Emit(OpCodes.Ldloc, baseSize); il.Emit(OpCodes.Callvirt, setSize);
        il.Emit(OpCodes.Ldarg_0); il.Emit(OpCodes.Ldfld, description);
        il.Emit(OpCodes.Ldc_I4_1); il.Emit(OpCodes.Callvirt, autoSize);
        il.Emit(OpCodes.Ret);

        selectedDisplay.Body.SimplifyMacros();
        il = selectedDisplay.Body.GetILProcessor();
        var call = il.Create(OpCodes.Ldarg_0);
        il.InsertAfter(descriptionUpdate, call);
        il.InsertAfter(call, il.Create(OpCodes.Ldarg_1));
        il.InsertAfter(call.Next, il.Create(OpCodes.Call, fit));
        selectedDisplay.Body.OptimizeMacros();
        game.MarkChanged(module.Assembly);
        return result;
    }
}
