(* examples/reaction_dsl.ml
 *
 * A simply-typed DSL for chemical reactions, showcasing FP idioms:
 *   1. Phantom types       — wrong reactant combinations are compile-time errors
 *   2. First-class values  — reactions compose via map/iter/apply
 *   3. Result monad (let) — readable, exception-free reaction pipelines
 *   4. SMARTS classifiers  — functional-group detection via RDKit
 *
 * Esterification note: an ester forms from an *alcohol* and a *carboxylic
 * acid* (Fischer esterification), not a ketone. A ketone has no –OH group
 * and cannot act as an acylating agent. The example below demonstrates
 * this: acetone is rejected at the classification step.*)

open Rdkit_ocaml
open Helper

(* ── 1. Phantom type tags ────────────────────────────────────────── *)
(* These are abstract types with no constructors. They only ever appear
   as the phantom parameter 'fg in tagged_mol, so the type carries a
   functional-group identity that the compiler can check without any
   runtime cost. *)

type alcohol
type carboxylic_acid
type ester
type amine
type amide

(* 'fg is the phantom parameter — it is never used at runtime. *)
type 'fg tagged_mol = {
  name   : string;
  smiles : string;
}

(* ── 2. SMARTS-based classifiers ─────────────────────────────────── *)

(* classify is polymorphic in 'fg; each as_X wrapper pins the phantom. *)
let classify (smarts : string) (group : string) smiles name
    : ('fg tagged_mol, string) result =
  let mol : molecule = { name; smiles } in
  if query_smiles mol smarts
  then Ok ({ name; smiles } : _ tagged_mol)
  else Error (Printf.sprintf "'%s' has no %s group" name group)

let as_alcohol smiles name : (alcohol tagged_mol, string) result =
  classify "[OX2H][CX4]" "alcohol" smiles name

let as_carboxylic_acid smiles name : (carboxylic_acid tagged_mol, string) result =
  classify "C(=O)[OH]" "carboxylic acid" smiles name

let as_amine smiles name : (amine tagged_mol, string) result =
  classify "[NX3;H2,H1;!$(NC=O)]" "primary/secondary amine" smiles name

(* ── 3. Reactions as first-class values ──────────────────────────── *)

type ('a, 'b, 'c) reaction = {
  name      : string;
  equation  : string;
  transform : 'a tagged_mol -> 'b tagged_mol -> ('c tagged_mol, string) result;
}

(* Simple product table driven by known examples.
   A production system would call run_reaction via the CFFI. *)
let lookup_product table alc acid =
  match List.find_opt (fun (a, b, _, _) -> a = alc.smiles && b = acid.smiles) table with
  | Some (_, _, pname, psmiles) -> Ok { name = pname; smiles = psmiles }
  | None -> Error (Printf.sprintf "No known product for %s + %s" alc.name acid.name)

let esterification : (alcohol, carboxylic_acid, ester) reaction = {
  name     = "Fischer Esterification";
  equation = "R-OH + R'-COOH -> R'-COO-R + H2O";
  transform = fun alc acid ->
    lookup_product [
      ("CCO", "CC(=O)O",        "ethyl acetate",  "CCOC(=O)C");
      ("CO",  "CC(=O)O",        "methyl acetate", "COC(=O)C");
      ("CCO", "OC(=O)c1ccccc1", "ethyl benzoate", "CCOC(=O)c1ccccc1");
    ] alc acid
}

let amide_coupling : (amine, carboxylic_acid, amide) reaction = {
  name     = "Amide Coupling";
  equation = "R-NH2 + R'-COOH -> R'-CO-NHR + H2O";
  transform = fun am acid ->
    lookup_product [
      ("CCN", "CC(=O)O", "N-ethylacetamide",  "CCNC(=O)C");
      ("CN",  "CC(=O)O", "N-methylacetamide", "CNC(=O)C");
    ] am acid
}

(* ── 4. Result-monad let* ────────────────────────────────────────── *)

let ( let* ) = Result.bind

(* ── 5. Helpers ──────────────────────────────────────────────────── *)

let rule () = print_string (String.make 60 '-' ^ "\n")

let show_result rxn_name = function
  | Ok m ->
    (* Round-trip through RDKit to get the canonical SMILES *)
    let canonical = get_canonical_smiles m.smiles in
    Printf.printf "  OK   %-22s  canonical: %s\n" m.name canonical
  | Error e ->
    Printf.printf "  ERR  [%s] %s\n" rxn_name e

(* ── 6. Demo ─────────────────────────────────────────────────────── *)

let () =
  Printf.printf "\n=== Reaction DSL — phantom-typed pipeline ===\n\n";

  (* Fischer esterification *)
  rule ();
  Printf.printf "%s\n  %s\n\n" esterification.name esterification.equation;

  show_result esterification.name (
    let* alc  = as_alcohol         "CCO"     "ethanol"     in
    let* acid = as_carboxylic_acid "CC(=O)O" "acetic acid" in
    esterification.transform alc acid
  );

  show_result esterification.name (
    let* alc  = as_alcohol         "CO"      "methanol"    in
    let* acid = as_carboxylic_acid "CC(=O)O" "acetic acid" in
    esterification.transform alc acid
  );

  (* Ketone rejected at the classification step *)
  rule ();
  print_endline "Attempting esterification with acetone (a ketone, not an acid):\n";

  show_result esterification.name (
    let* alc  = as_alcohol         "CCO"     "ethanol" in
    let* acid = as_carboxylic_acid "CC(=O)C" "acetone" in
    esterification.transform alc acid
  );

  (* Amide coupling *)
  rule ();
  Printf.printf "%s\n  %s\n\n" amide_coupling.name amide_coupling.equation;

  show_result amide_coupling.name (
    let* am   = as_amine           "CCN"     "ethylamine"  in
    let* acid = as_carboxylic_acid "CC(=O)O" "acetic acid" in
    amide_coupling.transform am acid
  );

  (* Higher-order: screen a list of alcohol candidates *)
  rule ();
  print_endline "Screening alcohols against acetic acid (reactions as first-class values):\n";

  let candidates = [
    ("CCO",        "ethanol");
    ("CO",         "methanol");
    ("c1ccccc1O",  "phenol");   (* aromatic alcohol — no known product here *)
  ] in
  List.iter (fun (smi, nm) ->
    show_result "screening" (
      let* alc  = as_alcohol         smi      nm           in
      let* acid = as_carboxylic_acid "CC(=O)O" "acetic acid" in
      esterification.transform alc acid
    )
  ) candidates;

  (* Type-safety summary *)
  rule ();
  print_endline "Compile-time type safety:\n";
  print_endline "  esterification : (alcohol, carboxylic_acid, ester) reaction";
  print_endline "  amide_coupling : (amine,   carboxylic_acid, amide)  reaction\n";
  print_endline "  Passing an [amine tagged_mol] where [alcohol tagged_mol] is";
  print_endline "  expected is a type error caught at compile time — no runtime";
  print_endline "  guard or dynamic dispatch needed."
