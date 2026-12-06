using Mono.Cecil;
using Mono.Cecil.Cil;

namespace AsmPatch;

sealed class SilksongShops : Patch
{
    public override string Name => "silksong-shops";
    public override string Summary => "Enlarge and center both Silksong shop layouts";
    public override Kind Kind => Kind.Screen;
    public override bool OptIn => true;

    public override Result Run(Game game, bool apply)
    {
        var assembly = game.Load("Assembly-CSharp");
        var module = assembly?.MainModule;
        var shop = module?.GetType("ShopMenuStock");
        var row = module?.GetType("ShopItemStats");
        var simple = module?.GetType("SimpleShopMenu");
        if (shop is null || row is null || simple is null)
            return Result.NotApplicable("Silksong shop types not found");
        if (shop.Methods.Any(m => m.Name == "ApplyR36SShopLayout"))
            return new Result { Outcome = Outcome.AlreadyApplied };
        var start = shop.Methods.Single(m => m.Name == "Start");
        var clip = row.Methods.Single(m => m.Name == "Update");
        var awake = simple.Methods.Single(m => m.Name == "Awake");
        var spot = awake.Body.Instructions.SingleOrDefault(i => i.Operand is MethodReference m && m.Name == "SetPosition2D");
        var template = shop.Fields.SingleOrDefault(f => f.Name == "templateItem");
        if (template is null || start.Body.Instructions.Count != 3 ||
            start.Body.Instructions[1].Operand is not MethodReference spawn || spawn.Name != "SpawnStock" ||
            clip.Body.Instructions.Count < 5 || clip.Body.Instructions[4].OpCode != OpCodes.Stloc_0 ||
            clip.Body.Instructions[3].Operand is not FieldReference vertical || vertical.Name != "y" ||
            spot?.Previous?.Operand is not FieldReference screen || screen.Name != "screenPos" ||
            spot.Next?.OpCode != OpCodes.Ret)
            return Result.Failed("unexpected Silksong shop method layout");

        var core = game.Load("UnityEngine.CoreModule")?.MainModule;
        if (core is null) return Result.Failed("UnityEngine.CoreModule missing");
        var result = new Result { Outcome = Outcome.Applied };
        result.Details.Add("Silksong stock shop and alternate shop layout");
        if (!apply) return result;

        TypeDefinition Type(string name) => core.GetType("UnityEngine." + name);
        MethodReference Api(string type, string name, params string[] parameters) =>
            module.ImportReference(Type(type).Methods.Single(m => m.Name == name &&
                m.Parameters.Select(p => p.ParameterType.Name).SequenceEqual(parameters) && !m.HasGenericParameters));
        FieldReference Field(string type, string name) =>
            module.ImportReference(Type(type).Fields.Single(f => f.Name == name));
        var getTransform = Api("Component", "get_transform");
        var getPosition = Api("Transform", "get_position");
        var setPosition = Api("Transform", "set_position", "Vector3");
        var getScale = Api("Transform", "get_localScale");
        var setScale = Api("Transform", "set_localScale", "Vector3");
        var parent = Api("Transform", "get_parent");
        var vec3 = Api("Vector3", ".ctor", "Single", "Single", "Single");
        var times = Api("Vector3", "op_Multiply", "Vector3", "Single");
        var y = Field("Vector3", "y");
        var scale = new FieldDefinition("R36SShopScale", FieldAttributes.Assembly, module.TypeSystem.Single);
        var offset = new FieldDefinition("R36SShopOffsetY", FieldAttributes.Assembly, module.TypeSystem.Single);
        shop.Fields.Add(scale);
        shop.Fields.Add(offset);

        var layout = new MethodDefinition("ApplyR36SShopLayout", MethodAttributes.Private, module.TypeSystem.Void);
        shop.Methods.Add(layout);
        layout.Body.InitLocals = true;
        var il = layout.Body.GetILProcessor();
        var transform = new VariableDefinition(module.ImportReference(Type("Transform")));
        var camera = new VariableDefinition(module.ImportReference(Type("Camera")));
        var position = new VariableDefinition(module.ImportReference(Type("Vector3")));
        var depth = new VariableDefinition(module.TypeSystem.Single);
        foreach (var local in new[] { transform, camera, position, depth }) layout.Body.Variables.Add(local);
        var done = il.Create(OpCodes.Ret);
        var noObject = il.Create(OpCodes.Pop);
        const float factor = 1.62f;
        il.Emit(OpCodes.Ldarg_0);
        il.Emit(OpCodes.Ldfld, template);
        il.Emit(OpCodes.Brfalse, done);
        il.Emit(OpCodes.Ldstr, "HudCamera");
        il.Emit(OpCodes.Call, Api("GameObject", "Find", "String"));
        il.Emit(OpCodes.Dup);
        il.Emit(OpCodes.Brfalse, noObject);
        il.Emit(OpCodes.Ldstr, "Camera");
        il.Emit(OpCodes.Callvirt, Api("GameObject", "GetComponent", "String"));
        il.Emit(OpCodes.Isinst, camera.VariableType);
        il.Emit(OpCodes.Stloc, camera);
        il.Emit(OpCodes.Ldloc, camera);
        il.Emit(OpCodes.Brfalse, done);
        il.Emit(OpCodes.Ldarg_0);
        il.Emit(OpCodes.Call, getTransform);
        il.Emit(OpCodes.Stloc, transform);
        il.Emit(OpCodes.Ldloc, transform);
        il.Emit(OpCodes.Callvirt, getPosition);
        il.Emit(OpCodes.Stloc, position);
        il.Emit(OpCodes.Ldloc, camera);
        il.Emit(OpCodes.Ldloc, position);
        il.Emit(OpCodes.Callvirt, Api("Camera", "WorldToViewportPoint", "Vector3"));
        il.Emit(OpCodes.Ldfld, Field("Vector3", "z"));
        il.Emit(OpCodes.Stloc, depth);

        void Viewport(float x, float yPosition)
        {
            il.Emit(OpCodes.Ldloc, camera);
            il.Emit(OpCodes.Ldc_R4, x);
            il.Emit(OpCodes.Ldc_R4, yPosition);
            il.Emit(OpCodes.Ldloc, depth);
            il.Emit(OpCodes.Newobj, vec3);
            il.Emit(OpCodes.Callvirt, Api("Camera", "ViewportToWorldPoint", "Vector3"));
        }

        il.Emit(OpCodes.Ldloc, transform);
        Viewport(0.50f, 0.50f);
        il.Emit(OpCodes.Ldloc, position);
        Viewport(0.68f, 0.51f);
        il.Emit(OpCodes.Call, Api("Vector3", "op_Subtraction", "Vector3", "Vector3"));
        il.Emit(OpCodes.Ldc_R4, factor);
        il.Emit(OpCodes.Call, times);
        il.Emit(OpCodes.Call, Api("Vector3", "op_Addition", "Vector3", "Vector3"));
        il.Emit(OpCodes.Callvirt, setPosition);
        il.Emit(OpCodes.Ldloc, transform);
        il.Emit(OpCodes.Ldloc, transform);
        il.Emit(OpCodes.Callvirt, getScale);
        il.Emit(OpCodes.Ldc_R4, factor);
        il.Emit(OpCodes.Call, times);
        il.Emit(OpCodes.Callvirt, setScale);
        il.Emit(OpCodes.Ldarg_0);
        il.Emit(OpCodes.Ldloc, transform);
        il.Emit(OpCodes.Callvirt, getPosition);
        il.Emit(OpCodes.Ldfld, y);
        il.Emit(OpCodes.Ldloc, position);
        il.Emit(OpCodes.Ldfld, y);
        il.Emit(OpCodes.Ldc_R4, factor);
        il.Emit(OpCodes.Mul);
        il.Emit(OpCodes.Sub);
        il.Emit(OpCodes.Stfld, offset);
        il.Emit(OpCodes.Ldarg_0);
        il.Emit(OpCodes.Ldc_R4, factor);
        il.Emit(OpCodes.Stfld, scale);
        il.Emit(OpCodes.Br, done);
        il.Append(noObject);
        il.Append(done);

        il = start.Body.GetILProcessor();
        var ret = start.Body.Instructions.Last();
        il.InsertBefore(ret, il.Create(OpCodes.Ldarg_0));
        il.InsertBefore(ret, il.Create(OpCodes.Call, layout));

        // Clip against the original world bounds, using the actual panel above the nested stock object.
        il = clip.Body.GetILProcessor();
        var store = clip.Body.Instructions[4];
        var owner = new VariableDefinition(shop);
        clip.Body.Variables.Add(owner);
        var lookup = new GenericInstanceMethod(module.ImportReference(Type("Component").Methods.Single(m =>
            m.Name == "GetComponentInParent" && m.HasGenericParameters && !m.HasParameters)));
        lookup.GenericArguments.Add(shop);
        foreach (var instruction in new[]
        {
            il.Create(OpCodes.Ldarg_0), il.Create(OpCodes.Call, getTransform),
            il.Create(OpCodes.Callvirt, parent), il.Create(OpCodes.Callvirt, parent),
            il.Create(OpCodes.Callvirt, lookup), il.Create(OpCodes.Stloc, owner),
            il.Create(OpCodes.Ldloc, owner), il.Create(OpCodes.Brfalse, store),
            il.Create(OpCodes.Ldloc, owner), il.Create(OpCodes.Ldfld, scale),
            il.Create(OpCodes.Ldc_R4, 0f), il.Create(OpCodes.Beq, store),
            il.Create(OpCodes.Ldloc, owner), il.Create(OpCodes.Ldfld, offset), il.Create(OpCodes.Sub),
            il.Create(OpCodes.Ldloc, owner), il.Create(OpCodes.Ldfld, scale), il.Create(OpCodes.Div),
        }) il.InsertBefore(store, instruction);

        // The alternate menu uses local row coordinates. Center and scale its root once.
        il = awake.Body.GetILProcessor();
        var positionField = spot.Previous;
        var receiver = positionField.Previous;
        receiver.OpCode = OpCodes.Ldc_R4;
        receiver.Operand = 0f;
        positionField.OpCode = OpCodes.Ldc_R4;
        positionField.Operand = 0f;
        il.InsertBefore(spot, il.Create(OpCodes.Newobj, Api("Vector2", ".ctor", "Single", "Single")));
        ret = spot.Next;
        foreach (var instruction in new[]
        {
            il.Create(OpCodes.Ldarg_0), il.Create(OpCodes.Call, getTransform), il.Create(OpCodes.Dup),
            il.Create(OpCodes.Callvirt, getScale), il.Create(OpCodes.Ldc_R4, 1.35f),
            il.Create(OpCodes.Call, times), il.Create(OpCodes.Callvirt, setScale),
        }) il.InsertBefore(ret, instruction);

        game.MarkChanged(assembly);
        return result;
    }
}
