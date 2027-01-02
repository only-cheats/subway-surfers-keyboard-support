// Subway Surfers Tastatur-Support (IL2CPP, ohne Hooks, ohne JIT)
#import <Foundation/Foundation.h>
#import <GameController/GameController.h>
#include <dlfcn.h>
#include <string.h>

typedef void *P;

#define API(ret, name, ...) static ret (*name)(__VA_ARGS__);
API(P, il2cpp_domain_get, void)
API(P *, il2cpp_domain_get_assemblies, P, size_t *)
API(P, il2cpp_assembly_get_image, P)
API(P, il2cpp_class_from_name, P, const char *, const char *)
API(P, il2cpp_class_get_methods, P, P *)
API(P, il2cpp_class_get_parent, P)
API(P, il2cpp_class_get_type, P)
API(P, il2cpp_type_get_object, P)
API(char *, il2cpp_type_get_name, P)
API(const char *, il2cpp_method_get_name, P)
API(uint32_t, il2cpp_method_get_param_count, P)
API(P, il2cpp_method_get_param, P, uint32_t)
API(P, il2cpp_runtime_invoke, P, P, P *, P *)

static void Log(NSString *msg) {
    NSLog(@"[SSKeys] %@", msg);
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/sskeys.log"];
    NSData *data = [[msg stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *f = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!f) { [data writeToFile:path atomically:YES]; return; }
    [f seekToEndOfFile];
    [f writeData:data];
    [f closeFile];
}

static BOOL LoadAPI(void) {
#define LOAD(n) if (!(n = dlsym(RTLD_DEFAULT, #n))) { Log(@"Symbol fehlt: " #n); return NO; }
    LOAD(il2cpp_domain_get) LOAD(il2cpp_domain_get_assemblies) LOAD(il2cpp_assembly_get_image)
    LOAD(il2cpp_class_from_name) LOAD(il2cpp_class_get_methods) LOAD(il2cpp_class_get_parent)
    LOAD(il2cpp_class_get_type) LOAD(il2cpp_type_get_object) LOAD(il2cpp_type_get_name)
    LOAD(il2cpp_method_get_name) LOAD(il2cpp_method_get_param_count)
    LOAD(il2cpp_method_get_param) LOAD(il2cpp_runtime_invoke)
    return YES;
}

static P FindClass(const char *ns, const char *name) {
    size_t count = 0;
    P *assemblies = il2cpp_domain_get_assemblies(il2cpp_domain_get(), &count);
    for (size_t i = 0; i < count; i++) {
        P k = il2cpp_class_from_name(il2cpp_assembly_get_image(assemblies[i]), ns, name);
        if (k) return k;
    }
    Log([NSString stringWithFormat:@"Klasse fehlt: %s.%s", ns, name]);
    return NULL;
}

// Sucht auch in Basisklassen. firstParam == NULL: Typ egal.
static P FindMethod(P klass, const char *name, uint32_t argc, const char *firstParam) {
    for (P k = klass; k; k = il2cpp_class_get_parent(k)) {
        P iter = NULL, m;
        while ((m = il2cpp_class_get_methods(k, &iter))) {
            if (strcmp(il2cpp_method_get_name(m), name) || il2cpp_method_get_param_count(m) != argc) continue;
            if (firstParam && strcmp(il2cpp_type_get_name(il2cpp_method_get_param(m, 0)), firstParam)) continue;
            return m;
        }
    }
    Log([NSString stringWithFormat:@"Methode fehlt: %s", name]);
    return NULL;
}

static P FindInstance(P klass) {
    P unity = FindClass("UnityEngine", "Object");
    if (!unity || !klass) return NULL;
    P find = FindMethod(unity, "FindObjectOfType", 1, "System.Type");
    if (!find) return NULL;
    P args[1] = { il2cpp_type_get_object(il2cpp_class_get_type(klass)) };
    P exc = NULL;
    P obj = il2cpp_runtime_invoke(find, NULL, args, &exc);
    return exc ? NULL : obj;
}

static void Call(const char *ns, const char *cls, const char *method, int *arg) {
    P klass = FindClass(ns, cls);
    P obj = FindInstance(klass);
    if (!obj) { Log([NSString stringWithFormat:@"Keine Instanz von %s (nicht im Lauf?)", cls]); return; }
    P m = FindMethod(klass, method, arg ? 1 : 0, NULL);
    if (!m) return;
    P args[1] = { arg };
    P exc = NULL;
    il2cpp_runtime_invoke(m, obj, arg ? args : NULL, &exc);
    if (exc) Log([NSString stringWithFormat:@"Exception in %s", method]);
}

// SYBO.Common.Input.InputAction
static void Send(int action) {
    Call("SYBO.RunnerCore.Character", "CharacterInputController", "OnInputAction", &action);
}

// Temporaer: Methoden und Felder der Eingabe-Klassen ins Log schreiben
static void Suche(void) {
    size_t (*classCount)(P) = dlsym(RTLD_DEFAULT, "il2cpp_image_get_class_count");
    P (*getClass)(P, size_t) = dlsym(RTLD_DEFAULT, "il2cpp_image_get_class");
    const char *(*className)(P) = dlsym(RTLD_DEFAULT, "il2cpp_class_get_name");
    const char *(*classNs)(P) = dlsym(RTLD_DEFAULT, "il2cpp_class_get_namespace");
    P (*getFields)(P, P *) = dlsym(RTLD_DEFAULT, "il2cpp_class_get_fields");
    const char *(*fieldName)(P) = dlsym(RTLD_DEFAULT, "il2cpp_field_get_name");
    if (!classCount || !getClass || !className || !classNs || !getFields || !fieldName) {
        Log(@"Suche: Symbol fehlt");
        return;
    }
    Log(@"Suche Start");
    size_t count = 0;
    P *assemblies = il2cpp_domain_get_assemblies(il2cpp_domain_get(), &count);
    for (size_t i = 0; i < count; i++) {
        P image = il2cpp_assembly_get_image(assemblies[i]);
        for (size_t c = 0; c < classCount(image); c++) {
            P k = getClass(image, c);
            const char *ns = classNs(k), *cn = className(k);
            if (strncmp(ns, "SYBO", 4) || strstr(ns, "CrossPromo")) continue;
            if (!strstr(ns, "Input") && !strstr(cn, "Input") && !strstr(cn, "Swipe")) continue;
            Log([NSString stringWithFormat:@"== %s.%s", ns, cn]);
            P iter = NULL, x;
            while ((x = getFields(k, &iter))) Log([NSString stringWithFormat:@"F %s", fieldName(x)]);
            iter = NULL;
            while ((x = il2cpp_class_get_methods(k, &iter)))
                Log([NSString stringWithFormat:@"M %s (%u)", il2cpp_method_get_name(x),
                     il2cpp_method_get_param_count(x)]);
        }
    }
    Log(@"Suche Ende");
}

static void Attach(GCKeyboard *keyboard) {
    if (!keyboard.keyboardInput) return;
    Log(@"Tastatur verbunden");
    keyboard.keyboardInput.keyChangedHandler = ^(GCKeyboardInput *input, GCControllerButtonInput *key,
                                                 GCKeyCode code, BOOL pressed) {
        if (!pressed) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            static BOOL ready = NO;
            if (!ready && !(ready = LoadAPI())) return;
            if (code == GCKeyCodeKeyQ)
                Call("SYBO.Subway", "BaseMainMenuSlice", "StartRun", NULL);   // Run starten
            else if (code == GCKeyCodeKeyE) Suche();
            else if (code == GCKeyCodeSemicolon) Send(1);      // links = ö
            else if (code == GCKeyCodeQuote) Send(2);     // rechts = ä
            else if (code == GCKeyCodeKeyW) Send(3);      // springen = w
            else if (code == GCKeyCodeKeyS) Send(4);      // ducken = s
            else if (code == GCKeyCodeSpacebar)
                Call("SYBO.Subway", "PowerupEventController", "HandleDoubleTap", NULL); // Hoverboard
        });
    };
}

__attribute__((constructor)) static void Init(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Log(@"Tweak geladen");
        [[NSNotificationCenter defaultCenter] addObserverForName:GCKeyboardDidConnectNotification
            object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) { Attach(n.object); }];
        if (GCKeyboard.coalescedKeyboard) Attach(GCKeyboard.coalescedKeyboard);
    });
}