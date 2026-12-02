{
  const parsers = require('../lib/parsers.js');

  function mergeSelect(obj1, obj2) {
    for (const attr of Object.keys(obj2)) {
      // direct merge if obj2 is not selected in obj1
      // (own properties only: "__proto__" or "constructor" must not resolve to Object.prototype
      // members, and a plain assignment to "__proto__" would replace the prototype of obj1)
      if (!Object.hasOwn(obj1, attr)) {
        Object.defineProperty(obj1, attr, { value: obj2[attr], writable: true, enumerable: true, configurable: true });
        continue;
      }

      // allow "a(b=c),a.d", but not "a(b=c),a(e=f)"
      if (
        Object.keys(obj1[attr]).some((option) => option !== 'select')
        && Object.keys(obj2[attr]).some((option) => option !== 'select')
      ) {
        throw new Error(`Cannot merge options of "${attr}"`);
      }

      // merge options
      for (const option of Object.keys(obj2[attr])) {
        if (option !== 'select') obj1[attr][option] = obj2[attr][option];
      }

      // merge subselects
      if (obj2[attr].select) {
        if (obj1[attr].select) mergeSelect(obj1[attr].select, obj2[attr].select);
        else obj1[attr].select = obj2[attr].select;
      }
    }
    return obj1;
  }

  function getLeaves(select) {
    const leaves = [];
    for (const key of Object.keys(select)) {
      leaves.push(...(
        select[key].select
            ? getLeaves(select[key].select)
            : [select[key]]
        )
      );
    }
    return leaves;
  }
}

// Select
select
  = head:attribute tail:(',' attribute)* {
      let obj = head;
      for (let i = 0, len = tail.length; i < len; i++) {
        obj = mergeSelect(obj, tail[i][1]);
      }
      return obj;
    }

// Attributes
attribute
  = combined_attribute
  / attr:single_attribute

combined_attribute
  = head:single_attribute '.' tail:attribute {
      for (const attr of Object.keys(head)) {
        if (head[attr].select) {
          // single_attribute was "a[b,c]" => append to all leaves
          getLeaves(head).forEach((sub) => {
            sub.select = tail;
          });
        } else {
          head[attr].select = tail;
        }
      }
      return head;
    }

single_attribute
  = sub:sub_select
  / name:ident options:options sub:sub_select? {
      if (sub) options.select = sub;
      return { [name]: options };
    }

sub_select
  = '[' select:select ']' sub:sub_select* {
      // "a[b,c][d,e]" => append "[d,e]" to each b and c:
      // Find all "leaves" of select (i.e. objects with no "select" property),
      // then append all sub nodes as new "select" property.
      getLeaves(select).forEach((obj) => {
        for (let i = 0, len = sub.length; i < len; i++) {
          obj.select = sub[i];
        }
      });
      return select;
    }

// Attribute options
options
  = options:option* {
      const obj = {};
      for (let i = 0, len = options.length; i < len; i++) {
        if (Object.hasOwn(obj, options[i][0])) {
            throw new Error(`Cannot redefine option "${options[i][0]}"`);
        }
        obj[options[i][0]] = options[i][1];
      }
      return obj;
    }

option
  = '(' key:option_key '=' val:option_value ')' {
      // "select" is not a valid option_key on its own, so it must stay a
      // pass-through option even though lib/parsers.js has an entry for it.
      if (key !== 'select' && Object.hasOwn(parsers, key)) return [key, parsers[key](val)];
      return [key, val];
    }

option_key
  = 'id'
  / 'aggregate'
  / 'filter'
  / 'limit'
  / 'order'
  / 'page'
  / 'search'
  / ident // pass through unknown options

option_value
  = parts:option_value_part+ { return parts.join(''); }

option_value_part
  = quoted_string
  / balanced_parentheses
  / chars:[^()"]+ { return chars.join(''); }

ident
  = chars:[A-Za-z0-9_{}]+ { return chars.join(''); }

balanced_parentheses
  = '(' v:option_value_part+ ')' { return '(' + v.join('') + ')'; }

// String handling
quoted_string
  = '"' ca:single_char* '"' { return '"' + ca.join('') + '"'; }

single_char
  = escaped_quotes
  / [^"]

escaped_quotes
  = '\\"'  { return '\\"';  }
